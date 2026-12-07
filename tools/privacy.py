"""공개 브리핑에 개인 맥락이 들어가지 않게 찾고 지우는 공용 검사. 표준 라이브러리만 쓴다.

브리핑을 gh-pages 에 올리는 두 경로가 같은 기준을 쓴다.
- tools/briefing_api.py (Claude API 생성기): 걸리면 모델에게 고치게 하고, 끝까지 남으면 올리지 않는다.
- tools/publish_briefing.py (보관함 md → JSON, 되돌리기·받침용): 걸린 문장을 빼고, 그래도 남으면 올리지 않는다.
"""

import re

# 공개 데이터에 들어가면 안 되는 개인 맥락. (정규식, 설명)
PRIVATE_PATTERNS = [
    (r"나한테", "'(왜) 나한테' 같은 개인 맥락"),
    (r"(?<![가-힣])주인(?!공)", "'주인'"),
    (r"(?<![가-힣])이\s*(PC|컴퓨터|노트북)", "'이 PC' 같은 특정 기기"),
    (r"(?<![가-힣])(내|우리)\s*(PC|컴퓨터|노트북|작업|프로젝트|저장소|팀)", "특정 개인의 PC·작업"),
    (r"보관함", "'보관함'"),
    (r"(?<![A-Za-z])[A-Za-z]:\\", "로컬 경로"),
    (r"orca[\\/]+vault|_work[\\/]+briefing", "보관함 경로"),
    (r"\.ts\.net\b", "내부 주소(테일넷 이름)"),
]
_COMPILED = [(re.compile(p), label) for p, label in PRIVATE_PATTERNS]
# 문장 끝(. ! ? 。) 뒤 공백에서 나눈다. "4.73" 처럼 공백 없는 점은 나누지 않는다.
_SENTENCE_END = re.compile(r"(?<=[.!?。])\s+")


def find(text):
    """text 안에서 처음 걸린 (설명, 찾은 글) 또는 None."""
    for rx, label in _COMPILED:
        m = rx.search(text)
        if m:
            return label, m.group(0)
    return None


def private_hits(obj):
    """dict·list·str 안의 개인 맥락 낱말 [(위치, 설명, 찾은 글)]. 한 문자열에 여러 종류가 걸리면 모두 낸다."""
    hits = []

    def walk(v, path):
        if isinstance(v, str):
            for rx, label in _COMPILED:
                m = rx.search(v)
                if m:
                    hits.append((path, label, m.group(0)))
        elif isinstance(v, list):
            for i, x in enumerate(v):
                walk(x, f"{path}[{i}]")
        elif isinstance(v, dict):
            for k, x in v.items():
                walk(x, f"{path}.{k}")

    walk(obj, "$")
    return hits


def scrub_text(text):
    """개인 맥락이 걸린 문장을 뺀 글과 뺀 문장 목록."""
    kept, removed = [], []
    for s in _SENTENCE_END.split(str(text or "").strip()):
        if not s:
            continue
        (removed if find(s) else kept).append(s)
    return " ".join(kept), removed


def scrub_briefing(b):
    """브리핑 dict 에서 개인 맥락 문장을 빼고(제자리에서 고침), 글이 비는 항목은 지운다.
    이름·저장소 이름·링크처럼 문장이 아닌 칸은 건드리지 않는다(남으면 private_hits 가 잡아 올리지 않게 한다).
    돌려주는 값: [(위치, 뺀 문장)]."""
    removed = []

    def take(path, text):
        kept, out = scrub_text(text)
        removed.extend((path, s) for s in out)
        return kept if out else text

    # 오늘의 세 줄(과 같은 순서의 위젯용 한 줄)
    heads = b.get("headline") or []
    shorts = b.get("headlineShort")
    keep_idx = []
    for i, h in enumerate(heads):
        heads[i] = take(f"$.headline[{i}]", h)
        short_hit = isinstance(shorts, list) and i < len(shorts) and find(shorts[i])
        if short_hit:
            removed.append((f"$.headlineShort[{i}]", shorts[i]))
        if heads[i].strip() and not short_hit:
            keep_idx.append(i)
        elif heads[i].strip():
            removed.append((f"$.headline[{i}]", heads[i]))  # 위젯 한 줄이 걸리면 같은 줄을 함께 뺀다
    if "headline" in b:
        b["headline"] = [heads[i] for i in keep_idx]
    if isinstance(shorts, list):
        b["headlineShort"] = [shorts[i] for i in keep_idx if i < len(shorts)]

    picks = []
    for i, p in enumerate(b.get("tryNow") or []):
        for key in ("summary", "what", "note"):
            if p.get(key):
                p[key] = take(f"$.tryNow[{i}].{key}", p[key])
        if p.get("tryIt") and find(p["tryIt"]):
            removed.append((f"$.tryNow[{i}].tryIt", p["tryIt"]))
            p["tryIt"] = ""
        picks.append(p)
    if "tryNow" in b:
        b["tryNow"] = picks

    for key in ("watch", "reference"):
        if key not in b:
            continue
        items = []
        for i, n in enumerate(b.get(key) or []):
            n["text"] = take(f"$.{key}[{i}].text", n.get("text", ""))
            if n["text"].strip():
                items.append(n)
            else:
                removed.append((f"$.{key}[{i}]", f"(글이 모두 빠져 항목을 지움: {n.get('name', '')})"))
        b[key] = items

    for i, r in enumerate(b.get("trending") or []):
        if r.get("summary"):
            r["summary"] = take(f"$.trending[{i}].summary", r["summary"])

    if "unchecked" in b:
        out = []
        for i, u in enumerate(b.get("unchecked") or []):
            u = take(f"$.unchecked[{i}]", u)
            if u.strip():
                out.append(u)
        b["unchecked"] = out
    return removed
