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

JSON 하나로만 답한다. 첫 칸 "check"에 자료에서 확인한 핵심 사실을 먼저 3줄 이내로 적은 뒤 나머지를 채운다.
{{
 "check": "자료에서 확인한 사실 메모",
 "name": "기술 이름(짧게)",
 "oneLine": "무엇인지 한 줄, 40자 안팎",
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


STORE_BUDGET = 850_000  # explain.json 을 이 바이트 안으로(Contents API 1MB 한도보다 넉넉히 아래)


def dump_store(store, budget=STORE_BUDGET):
    """올릴 글. budget 을 넘으면 generatedAt 이 오래된 설명부터 빼서 맞춘다(뺀 개수도 돌려준다)."""
    text = json.dumps(store, ensure_ascii=False, indent=1)
    dropped = 0
    if len(text.encode("utf-8")) <= budget:
        return text, dropped
    order = sorted(store["items"], key=lambda k: store["items"][k].get("generatedAt", ""))
    while order and len(text.encode("utf-8")) > budget:
        step = max(1, len(order) // 20)
        for k in order[:step]:
            del store["items"][k]
        dropped += step
        order = order[step:]
        text = json.dumps(store, ensure_ascii=False, indent=1)
    return text, dropped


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
    if made and not a.dry_run:
        store["updatedAt"] = dt.datetime.now(KST).isoformat(timespec="minutes")
        text, dropped = dump_store(store)
        if dropped:
            print(f"explain.json 크기를 맞추려고 오래된 설명 {dropped}개를 뺌")
        put("explain.json", text, f"data: 기술 설명 {made}개")
        print(f"explain.json 올림 (새로 {made}개)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
