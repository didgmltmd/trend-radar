"""지금 뜨는 기술마다 한국어 설명을 만들어 GitHub Pages의 explain.json에 올린다.

    python tools/explain.py               # 아직 설명이 없는 항목만 만든다(한 번에 최대 --limit개)
    python tools/explain.py --dry-run     # 모델을 부르지 않고 어떤 자료를 모았는지만 보인다
    python tools/explain.py --only <id>   # 한 항목만 (예: github:rtk-ai/rtk)

설명 칸: 무엇인지 · 왜 좋은지 · 왜 지금 반응이 좋은지 · 어디에 쓰는지 · 전에 비해 무엇이 나은지 · 해 보기.

지어내지 않게 하는 장치(모든 항목에 똑같이 건다):
- 모델에는 원문(README·글 본문·HN 댓글·모델 카드·GeekNews 요약)과 코드가 센 반응 수치만 준다.
- 원문에 없는 내용은 null로 두게 하고, 답에 원문·수치에 없는 숫자가 있으면 한 번 다시 쓰게 한다.
  그래도 남으면 그 칸만 비운다.
- 반응 수치(오늘 늘어난 스타, HN 점수·댓글)는 모델이 아니라 코드가 붙인다.

한 줄(oneLine)은 명사로 끝나는 이름표로 맞춘다: 프롬프트로 시키고, 끝의 서술격 조사·마침표는 코드가 지운다
(normalize_one_line). 이 다듬기는 저장된 설명에도 매번 걸어, 바뀐 것이 있으면 모델을 부르지 않고 다시 올린다.

모델: OpenAI 호환 API. 이 저장소 .env(커밋 안 함)의 LLM_BASE_URL · LLM_API_KEY · LLM_MODEL 을 읽는다.
주인 방침에 따라 학과 Gemma(무료)를 쓴다. 유료 API 주소를 넣지 않는다.
"""

import argparse
import datetime as dt
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "collector"))
from collect import clean, fetch  # noqa: E402
from local_env import read_env_file  # noqa: E402
from pages import current, put  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
PAGES_URL = "https://didgmltmd.github.io/trend-radar/"
KST = dt.timezone(dt.timedelta(hours=9))
KEEP_DAYS = 14
MATERIAL_CHARS = 14000   # 문맥 32K 안에 넉넉히 들게
FIELDS = ["oneLine", "what", "whyGood", "whyHot", "useCases", "vsBefore", "tryIt"]

PROMPT = """너는 개발자에게 새 기술을 설명하는 기자다. 아래 [자료]만 근거로, 처음 듣는 사람이 "이게 뭐고 왜 다들 보는지"를 1분 안에 알게 써라.

규칙
- [자료]에 없는 사실·숫자·이름은 쓰지 않는다. 자료로 알 수 없는 칸은 null.
- 한국어 해요체, 문장은 짧게. 영어 고유명사(도구 이름, 명령어)는 그대로.
- 광고 문구를 옮기지 말고 실제로 무엇을 하는지 쓴다.
- 성능 비교·순위·'최고/가장' 같은 말은 만든 쪽의 주장이다. 사실처럼 쓰지 말고 "만든 쪽은 ~라고 해요"로 밝힌다. oneLine에는 이런 주장을 넣지 않는다.
- "whyHot"은 [반응]의 수치와 [자료]의 댓글에서 읽히는 것만 쓴다. 댓글이 없으면 수치만 짧게 쓰고, 성능이 좋아서 같은 이유를 짐작해 붙이지 않는다. 댓글에 비판이 많으면 그것도 쓴다.
- "tryIt"은 자료에 나온 설치·실행 명령이 있을 때만 그 명령 그대로.
- "oneLine"은 문장이 아니라 명사로 끝나는 이름표로 쓴다. '~예요/~이에요/~입니다/~이다'나 마침표로 끝내지 않는다.
  좋은 예: "터미널에서 코딩 에이전트를 돌리는 CLI 도구"
  나쁜 예: "터미널에서 코딩 에이전트를 돌리는 CLI 도구예요."

JSON 하나로만 답한다. 첫 칸 "check"에 자료에서 확인한 핵심 사실을 먼저 3줄 이내로 적은 뒤 나머지를 채운다.
{{
 "check": "자료에서 확인한 사실 메모",
 "name": "기술 이름(짧게)",
 "oneLine": "무엇인지 한 줄, 40자 안팎, 명사로 끝남",
 "what": "무엇인지 2~3문장",
 "whyGood": "무엇이 좋은지 1~2문장 또는 null",
 "whyHot": "왜 지금 반응이 좋은지 1~2문장 또는 null",
 "useCases": ["어디에 쓸 수 있는지 짧게", "..."],
 "vsBefore": "전에 쓰던 것·비슷한 것에 비해 나은 점 1~2문장 또는 null",
 "tryIt": "설치·실행 명령 또는 null"
}}

[항목]
{title}
{url}

[반응]
{signals}

[자료]
{material}
"""


# ---------- 설정 ----------

def load_env():
    """.env 값(local_env 와 같은 규칙으로 읽음)에, .env 에 없는 LLM_* 만 환경 변수로 채운다."""
    env = read_env_file(ROOT / ".env")
    for k in ("LLM_BASE_URL", "LLM_API_KEY", "LLM_MODEL"):
        env.setdefault(k, os.environ.get(k, ""))
    return env


def gh_token():
    r = subprocess.run(["gh", "auth", "token"], capture_output=True, text=True)
    return r.stdout.strip() or None


# ---------- 자료 모으기 ----------

def page_text(url, limit=MATERIAL_CHARS):
    html = fetch(url)
    html = re.sub(r"(?is)<(script|style|nav|header|footer|svg)[^>]*>.*?</\1>", " ", html)
    return clean(html)[:limit]


def material_for(item, token):
    src, title = item["source"], item["title"]
    parts = []
    if item.get("subtitle"):
        parts.append(f"소개: {item['subtitle']}")
    try:
        if src == "github":
            readme = fetch(f"https://api.github.com/repos/{title}/readme", accept="application/vnd.github.raw",
                           token=token)
            parts.append("README:\n" + readme[:MATERIAL_CHARS])
        elif src == "hf-models":
            parts.append("모델 카드:\n" + fetch(f"https://huggingface.co/{title}/raw/main/README.md")[:MATERIAL_CHARS])
        elif src == "papers":
            pid = item["id"].split(":", 1)[1]
            p = json.loads(fetch(f"https://huggingface.co/api/papers/{pid}", accept="application/json"))
            parts.append("논문 초록:\n" + (p.get("summary") or ""))
        elif src == "hackernews":
            oid = item["id"].split(":", 1)[1]
            if item.get("url") and "news.ycombinator.com" not in item["url"]:
                try:
                    parts.append("본문:\n" + page_text(item["url"], 9000))
                except Exception as e:
                    parts.append(f"(본문을 열지 못함: {str(e)[:80]})")
            thread = json.loads(fetch(f"https://hn.algolia.com/api/v1/items/{oid}", accept="application/json"))
            comments = [clean(c.get("text") or "") for c in (thread.get("children") or [])[:10]]
            comments = [c[:600] for c in comments if c]
            if comments:
                parts.append("HN 댓글(상위):\n- " + "\n- ".join(comments))
        else:  # GeekNews·발표 글·Product Hunt·Lobsters
            parts.append("본문:\n" + page_text(item["url"], 9000))
    except Exception as e:
        parts.append(f"(자료 일부를 열지 못함: {str(e)[:120]})")
    return "\n\n".join(parts)[:MATERIAL_CHARS]


def signals_for(item, feed_date):
    s = []
    if item["source"] == "github":
        if item.get("value") is not None:
            s.append(f"오늘 늘어난 스타 {int(item['value']):,}개")
        if item.get("stars"):
            s.append(f"전체 스타 {item['stars']:,}개")
        if item.get("lists"):
            s.append("GitHub Trending 목록: " + ", ".join(item["lists"]))
    elif item["source"] == "hackernews":
        s.append(f"Hacker News {int(item.get('value') or 0):,}점, 댓글 {item.get('comments', 0):,}개")
    elif item["source"] == "hf-models":
        s.append(item.get("metric") or "")
        s.append("Hugging Face 트렌딩 목록에 올라 있음")
    elif item["source"] == "papers":
        s.append(f"Hugging Face 오늘의 논문 {item.get('metric') or ''}")
    else:
        s.append(f"{item.get('publisher') or item['source']}에 {item.get('publishedAt', '')} 올라온 글")
    if item.get("streakDays", 1) > 1:
        s.append(f"{item['streakDays']}일째 목록에 있음")
    s.append(f"수집 날짜 {feed_date}")
    return "\n".join(x for x in s if x)


# ---------- 모델 부르기와 검사 ----------

def call_llm(env, prompt, max_tokens=1400):
    body = {"model": env["LLM_MODEL"], "messages": [{"role": "user", "content": prompt}],
            "temperature": 0.2, "max_tokens": max_tokens}
    req = urllib.request.Request(env["LLM_BASE_URL"].rstrip("/") + "/chat/completions",
                                 data=json.dumps(body).encode(), method="POST",
                                 headers={"Content-Type": "application/json",
                                          # 서버 앞단이 파이썬 기본 머리글(Python-urllib)을 막는다(Cloudflare 1010)
                                          "User-Agent": "trend-radar/1.0",
                                          "Authorization": f"Bearer {env['LLM_API_KEY']}"})
    with urllib.request.urlopen(req, timeout=180) as r:
        return json.loads(r.read())["choices"][0]["message"]["content"]


def parse_json(text):
    """뜻이 분명한 작은 실수(코드 울타리, 앞뒤 군더더기, 잘못된 역슬래시)는 코드가 고쳐 읽는다."""
    t = re.sub(r"^```(?:json)?|```$", "", text.strip(), flags=re.M).strip()
    start, end = t.find("{"), t.rfind("}")
    if start < 0 or end < 0:
        return None
    t = t[start:end + 1]
    for attempt in (t, re.sub(r'\\(?!["\\/bfnrtu])', "", t)):
        try:
            return json.loads(attempt)
        except json.JSONDecodeError:
            continue
    return None


NUM_RE = re.compile(r"\d[\d,.]*")


def norm_num(n):
    return n.replace(",", "").rstrip(".")


def unsupported_numbers(data, source_text):
    have = {norm_num(n) for n in NUM_RE.findall(source_text)}
    bad = {}
    for k in FIELDS:
        v = data.get(k)
        text = " ".join(v) if isinstance(v, list) else (v or "")
        miss = [n for n in NUM_RE.findall(text) if norm_num(n) not in have and len(norm_num(n)) > 1]
        if miss:
            bad[k] = miss
    return bad


# ---------- 한 줄(oneLine) 다듬기 ----------
# 한 줄은 명사로 끝나는 이름표로 맞춘다("…도구예요." → "…도구"). 끝의 서술격 조사(이에요·예요·입니다·이다)와
# 한글 뒤 마침표 하나만 지우고, 동사("늘었다", "지원해요", "추가되었습니다", "선보입니다")와 영어는 건드리지 않는다.
# 앱(ios/Shared/OneLineText.swift 의 Clean.normalizedOneLine)이 같은 규칙을 한 번 더 건다. 바꾸면 둘을 함께 바꾸고
# 같은 견본 표(tools/tests/fixtures/oneline-cases.json)에 넣는다. 앱 쪽은 tools/tests/oneline_check.swift 가 확인한다.
# 모르면 지우지 않는다: 낱말을 자르는 것보다 문장 꼴이 남는 편이 낫다.

COPULA_ENDINGS = ("이에요", "입니다", "이다", "예요")
# 받침 없는 글자 뒤에서 지우지 않는 조사(까닭은 _strip_copula 주석).
VOWEL_GUARDED_ENDINGS = frozenset({"이에요", "이다"})
# 'X이다'가 동사인 낱말. 끝 낱말이 이것이면 조사가 아니므로 지우지 않는다.
# '들'로 끝나는 낱말(들이다·곁들이다·물들이다·길들이다·받아들이다, 복수 '도구들')은 _strip_copula 가 따로 막는다.
VERB_STEMS = frozenset({
    # 줄이다·높이다·보이다·먹이다·벌이다 …
    "줄", "높", "보", "먹", "죽", "붙", "녹", "늘", "속", "기울", "끓", "숙", "쌓", "놓", "쓰", "묶", "섞",
    "꺾", "덮", "엮", "깎", "닦", "볶", "움직", "모", "고", "아니", "벌", "졸", "삭", "썩", "꼬", "트", "끼", "쏘",
    "선보", "돋보", "엿보", "내보", "덧붙", "뒤섞",
    # 흉내말 + 이다(깜빡이다·반짝이다·끄덕이다·출렁이다 …)
    "깜빡", "깜박", "껌뻑", "끔뻑", "반짝", "번쩍", "번뜩", "번득", "끄덕", "끄떡", "까딱", "까닥", "꾸벅",
    "출렁", "일렁", "울렁", "철렁", "찰랑", "펄럭", "퍼덕", "파닥", "펄떡", "팔딱", "헐떡", "할딱", "허덕",
    "들썩", "들먹", "뒤척", "서성", "망설", "속삭", "글썽", "훌쩍", "끈적", "덜컹", "꿈쩍", "꿈적", "기웃",
    "갸웃", "뒤뚱", "지껄", "끼적", "끄적", "긁적",
})


def _hangul_syllable(ch):
    return "가" <= ch <= "힣"


def _no_final_consonant(ch):
    """받침 없는 한글 글자인지(가·도·이 …)."""
    return _hangul_syllable(ch) and (ord(ch) - 0xAC00) % 28 == 0


def _strip_copula(t):
    """끝의 서술격 조사 하나를 지운 글. 지울 것이 없거나 지우면 안 되면 None."""
    for suffix in COPULA_ENDINGS:
        if not t.endswith(suffix):
            continue
        rest = t[: -len(suffix)]
        if not rest or rest[-1].isspace():
            return None  # 조사가 낱말에 붙어 있지 않음
        # 받침 없는 글자 뒤의 '이에요'·'이다'는 '이'가 이름 끝일 수 있다: "게이트웨이에요"(게이트웨이+에요 오기),
        # "게이트웨이다"(게이트웨이+다). 지우면 "게이트웨"가 되므로 남긴다("도구이다"처럼 바른 꼴도 남지만 자르는 것보다 낫다).
        # '입니다'는 받침 없는 이름 뒤에 그대로 붙으므로("도구입니다") 이 조건을 걸지 않는다.
        if suffix in VOWEL_GUARDED_ENDINGS and _no_final_consonant(rest[-1]):
            return None
        word = rest.split()[-1]
        if word in VERB_STEMS or word.endswith("들"):
            return None
        return rest
    return None


def _one_line_pass(t):
    t = t.strip()
    if len(t) >= 2 and t.endswith(".") and not t.endswith("..") and _hangul_syllable(t[-2]):
        t = t[:-1].rstrip()
    stripped = _strip_copula(t)
    return t if stripped is None else stripped


def normalize_one_line(s):
    """한 줄을 이름표 꼴로 맞춘다. 문자열이 아니면 그대로. 두 번 걸어도 결과가 같다(멱등)."""
    if not isinstance(s, str):
        return s
    once = _one_line_pass(s)
    # 한 번 더 다듬어지는 글(예: '…이다이다')은 어디까지 지울지 모르므로 앞뒤 공백만 지운다
    return once if _one_line_pass(once) == once else s.strip()


def normalize_store(store):
    """저장된 설명 모두의 oneLine 을 다듬는다(모델을 부르지 않음). 바뀐 개수."""
    changed = 0
    for e in store.get("items", {}).values():
        if isinstance(e, dict) and isinstance(e.get("oneLine"), str):
            fixed = normalize_one_line(e["oneLine"])
            if fixed != e["oneLine"]:
                e["oneLine"] = fixed
                changed += 1
    return changed


def explain_item(env, item, feed_date, token):
    material = material_for(item, token)
    signals = signals_for(item, feed_date)
    prompt = PROMPT.format(title=item["title"], url=item["url"], signals=signals, material=material)
    source_text = material + "\n" + signals + "\n" + item["title"]
    data, note = None, ""
    for attempt in range(2):
        raw = call_llm(env, prompt + note)
        data = parse_json(raw)
        if not isinstance(data, dict):
            note = "\n\n(앞 답이 JSON 하나가 아니었다. JSON 하나로만 다시 답하라.)"
            continue
        bad = unsupported_numbers(data, source_text)
        if not bad:
            break
        note = ("\n\n(앞 답의 다음 숫자는 자료에 없다: "
                + json.dumps(bad, ensure_ascii=False) + ". 자료에 있는 숫자만 쓰거나 그 문장을 빼고 다시 답하라.)")
    if not isinstance(data, dict):
        return None
    for k in unsupported_numbers(data, source_text):  # 두 번째에도 남은 칸은 비운다
        data[k] = None
    out = {k: data.get(k) for k in ["name", *FIELDS]}
    if isinstance(out.get("useCases"), str):
        out["useCases"] = [out["useCases"]]
    out["oneLine"] = normalize_one_line(out.get("oneLine"))
    if not out.get("oneLine") or not out.get("what"):
        return None
    out.update({"id": item["id"], "source": item["source"], "url": item["url"],
                "generatedAt": dt.datetime.now(KST).isoformat(timespec="minutes"),
                "basis": [x for x in ("README" if item["source"] == "github" else None,
                                      "HN 댓글" if item["source"] == "hackernews" else None) if x]})
    return out


# ---------- 고를 항목 ----------

def candidates(feed):
    picks, seen = [], set()

    def add(xs, n):
        for x in xs[:n]:
            if x["id"] not in seen:
                seen.add(x["id"])
                picks.append(x)

    add(feed.get("hot", []), 12)
    add(feed.get("github", []), 15)
    add([x for x in feed.get("hackernews", []) if x.get("topics")], 12)
    add(feed.get("hfModels", []), 8)
    add([x for x in feed.get("fresh", []) if x["source"] in ("geeknews", "announcements", "producthunt")
         and x.get("topics")], 15)
    add(feed.get("papers", []), 5)
    return picks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=25)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--only")
    ap.add_argument("--redo", action="store_true", help="이미 있는 설명도 다시 만든다(규칙을 고친 뒤)")
    a = ap.parse_args()

    env = load_env()
    if not a.dry_run and not all(env.get(k) for k in ("LLM_BASE_URL", "LLM_API_KEY", "LLM_MODEL")):
        print(".env에 LLM_BASE_URL · LLM_API_KEY · LLM_MODEL 이 없어 설명을 만들지 않는다", file=sys.stderr)
        return 1
    token = gh_token()
    feed = json.loads(fetch(PAGES_URL + "feed.json", accept="application/json"))
    _, old_text = current("explain.json")
    store = json.loads(old_text) if old_text else {"version": 1, "items": {}}

    cutoff = (dt.datetime.now(KST) - dt.timedelta(days=KEEP_DAYS)).isoformat()
    store["items"] = {k: v for k, v in store["items"].items() if v.get("generatedAt", "") >= cutoff}
    # 전에 만든 설명도 한 줄 규칙에 맞춘다(모델을 부르지 않음). 바뀐 것이 있으면 새 설명이 없어도 올린다.
    tidied = normalize_store(store)
    if tidied:
        print(f"한 줄 다듬음 {tidied}개(저장된 설명)")

    todo = [x for x in candidates(feed) if (a.only and x["id"] == a.only) or (not a.only and (a.redo or x["id"] not in store["items"]))]
    todo = todo[: a.limit]
    print(f"설명할 항목 {len(todo)}개 (이미 있음 {len(store['items'])}개)")
    made = 0
    for x in todo:
        t0 = time.time()
        if a.dry_run:
            m = material_for(x, token)
            print(f"- {x['id']}: 자료 {len(m):,}자 | {signals_for(x, feed['date']).splitlines()[0]}")
            continue
        try:
            e = explain_item(env, x, feed["date"], token)
        except (urllib.error.URLError, TimeoutError, KeyError) as err:
            print(f"- {x['id']}: 모델 호출 실패 {str(err)[:120]}")
            continue
        if e:
            store["items"][x["id"]] = e
            made += 1
            print(f"- {x['id']}: {e['oneLine']} ({time.time() - t0:.0f}초)")
        else:
            print(f"- {x['id']}: 설명을 만들지 못함")
    if (made or tidied) and not a.dry_run:
        store["updatedAt"] = dt.datetime.now(KST).isoformat(timespec="minutes")
        message = f"data: 기술 설명 {made}개" if made else f"data: 기술 설명 한 줄 다듬기 {tidied}개"
        put("explain.json", json.dumps(store, ensure_ascii=False, indent=1), message)
        print(f"explain.json 올림 (새로 {made}개, 한 줄 다듬음 {tidied}개)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
