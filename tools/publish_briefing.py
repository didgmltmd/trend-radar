"""아침 브리핑(마크다운)을 위젯용 JSON으로 바꿔 GitHub Pages 브랜치에 올린다.

    python tools/publish_briefing.py                 # 가장 최근 브리핑을 올린다(바뀌지 않았으면 건너뜀)
    python tools/publish_briefing.py --dry-run       # 올리지 않고 JSON만 출력
    python tools/publish_briefing.py --file <md>     # 특정 파일

지금은 Actions '아침 브리핑'(tools/briefing_api.py, Claude API)이 브리핑을 만들어 올린다. 이 스크립트는 예전 방식으로
되돌릴 때와, 매시간 작업(tools/tick.py)이 그날 API 브리핑을 못 올렸을 때 대신 올리는 받침으로 쓴다.
보관함 브리핑은 Orca 자동 실행 '최신 기술 트렌드'가 매일 오전 9시에 쓴다. 이 스크립트는 그 파일을 읽기만 한다.
공개 주소에 올라가므로 개인 사정을 적은 줄('왜 나한테')은 빼고, 개인 맥락 낱말(tools/privacy.py, 생성기와 같은 기준)이
걸린 문장도 뺀다. 그래도 이름 등에 남으면 올리지 않는다(--dry-run 도 같은 검사를 하고 걸린 곳을 보여 준다).
종료 코드: 0 올림(또는 바뀐 것 없음), 2 내용 때문에 올리지 않음(형식·개인 맥락), 1 그 밖의 실패(파일 없음·올리기 실패).
올리기는 gh CLI의 로그인(이 PC의 키링)으로 GitHub Contents API를 부른다. 저장소를 꺼내 둘 필요가 없다.
"""

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from pages import current, put  # noqa: E402
from privacy import private_hits, scrub_briefing  # noqa: E402

BRIEFING_DIR = Path(r"D:\orca\vault\_work\briefing")
PRIVATE_LABELS = ("왜 나한테",)  # 공개하지 않는 줄
REFUSED = 2  # 내용 때문에 올리지 않음(같은 파일로 다시 해도 같다). tools/tick.py 가 이 값으로 다시 시도할지 가린다
URL_RE = re.compile(r"https?://[^\s\]\)>,]+")

SECTIONS = [
    ("headline", ("오늘의 세 줄",)),
    ("tryNow", ("바로 써 볼 만함",)),
    ("watch", ("지켜볼 만함",)),
    ("reference", ("참고",)),
    ("trending", ("GitHub Trending",)),
    ("unchecked", ("확인 못 한 출처",)),
]


def strip_md(s):
    s = re.sub(r"\[(https?://[^\]]+)\]", "", s)          # [링크] 꼴
    s = re.sub(r"\[([^\]]+)\]\((https?://[^)]+)\)", r"\1", s)
    s = URL_RE.sub("", s)
    s = s.replace("**", "").replace("`", "")
    s = re.sub(r":\s*\)", ")", s)                         # 링크를 뺀 자리에 남은 ': )'
    s = re.sub(r"\(\s*\)", "", s)
    return re.sub(r"\s+", " ", s).strip(" -—:")


def links(s):
    return [u.rstrip(".") for u in URL_RE.findall(s)]


def section_of(line):
    bare = line.lstrip("#").strip()
    for key, names in SECTIONS:
        if any(bare.startswith(n) for n in names):
            return key
    return None


def parse(md):
    lines = md.splitlines()
    title = next((l.lstrip("#").strip() for l in lines if l.strip()), "")
    date = re.search(r"\d{4}-\d{2}-\d{2}", title)
    out = {"title": title, "date": date.group(0) if date else None, "headline": [], "tryNow": [],
           "watch": [], "reference": [], "trending": [], "unchecked": []}
    sec, cur = None, None
    for raw in lines[1:]:
        line = raw.rstrip()
        if not line.strip() or line.strip().startswith("```"):
            continue
        s = section_of(line)
        if s and (line.lstrip().startswith("#") or len(line.strip()) < 40):
            sec, cur = s, None
            continue
        text = line.strip()
        if sec == "headline":
            m = re.match(r"^\d+[.)]\s*(.+)", text)
            if m:
                out["headline"].append(strip_md(m.group(1)))
        elif sec == "tryNow":
            if text.startswith("- "):
                if cur is None:
                    continue
                m = re.match(r"-\s*([^:]+):\s*(.*)", text)
                if not m:
                    continue
                label, body = m.group(1).strip(), m.group(2)
                if label in PRIVATE_LABELS:
                    continue
                key = {"무엇": "what", "해 보기": "tryIt", "링크": "link"}.get(label)
                if key == "link":
                    cur["links"] += links(body)
                    note = strip_md(body)
                    if note:
                        cur["note"] = note
                elif key:
                    cur[key] = strip_md(body)
                    cur["links"] += [u for u in links(body) if u not in cur["links"]]
            else:
                name = text.lstrip("#").strip()
                parts = re.split(r"\s+—\s+", name, maxsplit=1)
                cur = {"name": strip_md(parts[0]), "summary": strip_md(parts[1]) if len(parts) > 1 else "",
                       "links": []}
                out["tryNow"].append(cur)
        elif sec in ("watch", "reference"):
            if not text.startswith("- "):
                continue
            body = text[2:]
            m = re.match(r"\*\*(.+?)\*\*\s*—?\s*(.*)", body)
            name, rest = (m.group(1), m.group(2)) if m else ("", body)
            out[sec].append({"name": strip_md(name), "text": strip_md(rest), "links": links(rest)})
        elif sec == "trending":
            if not text.startswith("|") or set(text) <= set("|-: "):
                continue
            cells = [c.strip() for c in text.strip("|").split("|")]
            if len(cells) < 4 or cells[0] == "저장소":
                continue
            out["trending"].append({"repo": cells[0], "summary": cells[1], "language": cells[2],
                                    "starsToday": cells[3]})
        elif sec == "unchecked":
            if text.startswith("- "):
                out["unchecked"].append(strip_md(text[2:]))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--file")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    if a.file:
        md_path = Path(a.file)
    else:
        files = sorted(p for p in BRIEFING_DIR.glob("????-??-??.md"))
        if not files:
            print("브리핑 파일이 없다", file=sys.stderr)
            return 1
        md_path = files[-1]
    data = parse(md_path.read_text(encoding="utf-8"))
    if not data["date"] or not data["headline"]:
        print(f"{md_path.name}: 형식을 읽지 못해 올리지 않는다(날짜·오늘의 세 줄 없음)", file=sys.stderr)
        return REFUSED
    for path, sentence in scrub_briefing(data):
        print(f"개인 맥락이라 뺌 {path}: {sentence[:120]}", file=sys.stderr)
    hits = private_hits(data)
    if hits:
        for path, label, found in hits:
            print(f"개인 맥락이 남음 {path} ({label}: '{found}')", file=sys.stderr)
        print(f"{md_path.name}: 개인 맥락이 남아 올리지 않는다", file=sys.stderr)
        return REFUSED
    if not data["headline"]:
        print(f"{md_path.name}: 개인 맥락을 빼고 나니 오늘의 세 줄이 비어 올리지 않는다", file=sys.stderr)
        return REFUSED
    data["version"] = 1
    data["sourceHash"] = hashlib.sha256(md_path.read_bytes()).hexdigest()[:12]  # 보관함 원본 md 의 해시(내용 해시가 아니라서 tick 이 API 판과 가른다)
    text = json.dumps(data, ensure_ascii=False, indent=1)
    if a.dry_run:
        print(text)
        return 0
    try:
        changed = put(f"briefing/{data['date']}.json", text, f"data: {data['date']} 브리핑")
        _, latest = current("briefing/latest.json")
        try:
            latest_date = json.loads(latest).get("date") if latest else None
        except ValueError:
            latest_date = None
        if not latest_date or latest_date <= data["date"]:  # 지난 날짜 파일로 최신 브리핑을 되돌리지 않는다
            changed |= put("briefing/latest.json", text, f"data: 최신 브리핑 {data['date']}")
    except RuntimeError as e:
        print(f"올리기 실패: {e}", file=sys.stderr)
        return 1
    print(f"{data['date']} 브리핑 {'올림' if changed else '바뀐 것 없음'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
