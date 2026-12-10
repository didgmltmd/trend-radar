"""같은 소식 잇기 그림자 운행: 화면에 내지 않고 이 PC 에만 기록한다. 이 PC 의 매시간 작업(tick.py)이 수집 확인 뒤에 부른다.

    python -X utf8 tools/links_shadow.py                            # 한 회차(공개 feed.json, 학과 Gemma)
    python -X utf8 tools/links_shadow.py --feed f.json --out DIR    # 파일에서 읽기·다른 폴더에 쓰기(손 실행·시험)
    python -X utf8 tools/links_shadow.py --no-gemma                 # 번역 없이(주소·열쇠 연결만)
    python -X utf8 tools/links_shadow.py --report                   # 판정 집계(7일 뒤): 틀린 연결 비율·95% 구간

하는 일(한 회차)
  1. 공개 feed.json 을 받아 실린 항목을 기억 파일(links-memory.json, 7일)에 더한다.
  2. 기억에서 제목에 한글이 있는 항목(GeekNews 등)을 학과 Gemma 로 영어 제목으로 옮긴다. 옮긴 것은 translations.jsonl 에
     캐시해 같은 제목을 다시 묻지 않는다. 동시 2개, 429·503 등은 쉬었다 다시, 회차 시간 상한(--budget)을 넘기지 않는다.
     서버가 안 되면 그 회차는 이미 옮긴 것만 쓴다(번역 없는 항목은 한↔영 연결이 빠질 뿐 틀리지 않는다).
  3. links.py 로 잇는다: 주소·열쇠 연결 + 번역 다리(옮긴 영어 제목과 다른 출처 제목의 BM25). 제목 글자만으로 잇는 연결은
     끈다(SHADOW_CONFIG).
  4. 이 PC 에만 쓴다(%LOCALAPPDATA%\\trend-radar\\links-shadow\\): links.json, links-memory.json, translations.jsonl,
     runs.jsonl(회차마다 한 줄: 시각·항목 수·연결 수·종류별 수·Gemma 호출 수·걸린 초·오류),
     pairs-to-judge.csv(처음 본 연결만 누적, '판정' 칸은 사람이 채운다). gh-pages·Pages·저장소에는 아무것도 올리지 않는다.

판정(사람): pairs-to-judge.csv 의 '판정' 칸에 맞으면 1, 틀리면 0 을 적는다(같은 사건·같은 글이면 맞음, 같은 소동의 다른
  글·후속 글은 틀림). --report 가 종류별로 세어 틀린 연결 비율과 정밀도 95% 하한(Wilson)을 낸다. 목표: 판정한 쌍 150개 이상에서
  틀린 연결 5% 이하(정밀도 0.95, 하한 0.90).

기간과 스위치
  - 첫 회차 시각을 shadow-state.json 에 적고, 그로부터 SHADOW_DAYS(7일)가 지나면 아무 일도 하지 않고 한 줄만 찍는다.
    다시 돌리려면 shadow-state.json 을 지운다.
  - 환경 변수나 저장소 .env 의 LINKS_SHADOW=off 이면 곧바로 쉰다.
Gemma 주소·열쇠·모델 이름은 .env(LLM_BASE_URL · LLM_API_KEY · LLM_MODEL)에서만 읽고 찍지 않는다. 유료 API 주소를 넣지 않는다.
"""

import argparse
import concurrent.futures
import csv
import datetime as dt
import hashlib
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import links as L  # noqa: E402
from local_env import setting  # noqa: E402

FEED_URL = "https://didgmltmd.github.io/trend-radar/feed.json"
KST = dt.timezone(dt.timedelta(hours=9))
LOCAL_DIR = Path(os.environ.get("LOCALAPPDATA") or Path.home()) / "trend-radar"
OUT_DIR = LOCAL_DIR / "links-shadow"
SHADOW_DAYS = 7
BUDGET_S = 150            # 한 회차 시간 상한(초). tick 은 이 위에 180초 하드 상한을 건다
LINK_RESERVE_S = 25       # 잇기·쓰기에 남겨 두는 초(이만큼 남으면 새 번역을 묻지 않는다)
WORKERS = 2               # Gemma 동시 호출 상한(학과 서버 예의)
UA = "trend-radar/1.0"    # 서버 앞단이 파이썬 기본 머리글을 막는다(explain.py 와 같음)
RETRY_STATUS = (0, 429, 502, 503, 504, 524)   # 쉬었다 다시 묻는 상태(0 = 시간 초과·연결 끊김)
STOP_STATUS = (401, 403, 404)                 # 설정 문제: 이번 회차는 더 묻지 않는다
DOWN_AFTER = 4            # 연달아 이만큼 실패하면 서버가 내려간 것으로 보고 이번 회차는 더 묻지 않는다

STATE_NAME = "shadow-state.json"
CACHE_NAME = "translations.jsonl"
RUNS_NAME = "runs.jsonl"
PAIRS_NAME = "pairs-to-judge.csv"
PAIR_FIELDS = ("시각", "종류", "세부", "점수", "제목A", "제목B", "옮긴 제목", "주소A", "주소B", "판정", "idA", "idB")
KIND_LABEL = {"url": "주소", "site": "주소", "bridge": "번역"}   # 나머지(repo·release·arxiv·hf·hn·video 등)는 '열쇠'

# 번역 프롬프트: 측정 때 쓴 ko2en v2 와 같은 글(형식 검사에 걸리면 retry 판으로 한 번 더)
PROMPT_ID = "ko2en:v2"
PROMPTS = {
    "ko2en:v2": (
        "Translate the Korean tech-news headline into one English headline.\n\n"
        "Rules:\n"
        "- Output exactly one line: the English headline only. No quotes around it, no notes, no alternatives.\n"
        "- Words already written in Latin letters or digits in the source (product names, company names, versions, numbers, "
        "code identifiers) are copied unchanged.\n"
        "- Everything written in Hangul must be translated into English, including quoted phrases and loanwords "
        "(에이전트 → agent, 하네스 → harness). A brand name that exists only in Hangul is romanized. The output must contain no Hangul.\n"
        "- Translate plainly and literally, the way an English tech headline would be written. "
        "Do not add facts, names or numbers that are not in the source, and do not drop any.\n\n"
        "Korean headline: {text}\n"
        "English headline:"
    ),
    "ko2en:v2-retry": (
        "Translate the Korean tech-news headline into one English headline.\n\n"
        "A previous attempt was rejected because it was empty, too long, or still contained Hangul. "
        "Translate or romanize EVERY Hangul word; copy only Latin-script words and numbers unchanged. "
        "Do not add anything that is not in the source. Output one line, English only.\n\n"
        "Korean headline: {text}\n"
        "English headline:"
    ),
}
RETRY_ON = {"empty", "hangul-left", "too-long"}
HANGUL = re.compile(r"[가-힣]")


def now_kst():
    return dt.datetime.now(KST)


def write_atomic(path, text):
    path = Path(path)
    tmp = path.with_name(path.name + ".tmp")
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, path)


# ---------------------------------------------------------------- 기간·스위치


def switched_off():
    return setting("LINKS_SHADOW").lower() in ("off", "0", "false", "no")


def shadow_window(out_dir, now):
    """→ (시작 시각, 끝 시각). 기록이 없으면 지금을 시작으로 적는다. 있는데 읽지 못하면 ValueError(회차를 건너뛴다)."""
    path = Path(out_dir) / STATE_NAME
    if path.exists():
        started = dt.datetime.fromisoformat(json.loads(path.read_text(encoding="utf-8"))["startedAt"])
    else:
        started = now
        write_atomic(path, json.dumps({"startedAt": now.isoformat(timespec="seconds"), "days": SHADOW_DAYS}) + "\n")
    return started, started + dt.timedelta(days=SHADOW_DAYS)


# ---------------------------------------------------------------- 피드·기억


def fetch_feed(url=FEED_URL, timeout=30):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())


def feed_items(feed):
    """feed 사전 → 실린 항목(목록마다 겹치면 처음 것). 주제·출처 목록(id·source 가 없는 것)은 뺀다."""
    out = {}
    for v in feed.values():
        if isinstance(v, list):
            for x in v:
                if isinstance(x, dict) and x.get("id") and x.get("source"):
                    out.setdefault(x["id"], x)
    return list(out.values())


def load_memory(path):
    """기억 파일 → 항목 목록. 없으면 []. 있는데 읽지 못하면 예외(빈 기억으로 덮어쓰지 않게)."""
    path = Path(path)
    if not path.exists():
        return []
    return json.loads(path.read_text(encoding="utf-8"))["items"]


# ---------------------------------------------------------------- 번역(학과 Gemma)


def clean_line(raw):
    """모델 답 → (한 줄, 형식 깃발). 뜻이 분명한 군더더기(따옴표, 머리말)는 코드가 뗀다."""
    flags = []
    t = (raw or "").strip()
    if not t:
        return "", ["empty"]
    lines = [x.strip() for x in t.splitlines() if x.strip()]
    if len(lines) > 1:
        flags.append("multi-line")
    line = lines[0]
    m = re.match(r"^(?:english headline|english|translation)\s*[:：]\s*(.+)$", line, flags=re.I)
    if m:
        line = m.group(1).strip()
        flags.append("label-prefix")
    if len(line) >= 2 and line[0] in "\"'“‘`" and line[-1] in "\"'”’`":
        line = line[1:-1].strip()
        flags.append("quoted")
    line = re.sub(r"^\*\*(.+)\*\*$", r"\1", line)
    if not line:
        flags.append("empty")
    if line and HANGUL.search(line):
        flags.append("hangul-left")
    return line, flags


def check_len(src, out, flags):
    return flags + (["too-long"] if out and len(out) > max(160, 4 * len(src)) else [])


def cache_key(prompt_id, text):
    return hashlib.sha1((prompt_id + "\n" + text).encode("utf-8")).hexdigest()[:20]


def load_cache(path):
    """번역 캐시(jsonl) → {열쇠: 기록}. 깨진 줄(도중에 끊긴 회차)은 건너뛴다."""
    out = {}
    path = Path(path)
    if not path.exists():
        return out
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            r = json.loads(line)
        except ValueError:
            continue
        if isinstance(r, dict) and r.get("key") and r.get("out"):
            out[r["key"]] = r
    return out


class Gemma:
    """학과 Gemma(OpenAI 호환 /chat/completions). 호출 수·걸린 초·오류 종류만 센다(주소·열쇠·답 원문은 찍지 않는다)."""

    def __init__(self, base_url, api_key, model, deadline, post=None, sleep=time.sleep, clock=time.monotonic):
        self.base_url, self.api_key, self.model = base_url.rstrip("/"), api_key, model
        self.deadline, self.sleep, self.clock = deadline, sleep, clock
        self._post = post or self._http_post
        self.lock = threading.Lock()
        self.pause_until = 0.0
        self.calls = 0
        self.seconds = 0.0
        self.errors = []
        self.fails_in_row = 0
        self.down = False

    def _http_post(self, prompt, timeout):
        body = {"model": self.model, "messages": [{"role": "user", "content": prompt}], "temperature": 0.0,
                "max_tokens": 120}
        req = urllib.request.Request(self.base_url + "/chat/completions", data=json.dumps(body).encode("utf-8"),
                                     method="POST", headers={"Content-Type": "application/json", "User-Agent": UA,
                                                             "Authorization": f"Bearer {self.api_key}"})
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read())["choices"][0]["message"]["content"] or ""

    def ask(self, prompt):
        """→ 답 글 또는 None(실패·시간 상한·서버 내려감)."""
        for attempt in range(3):
            with self.lock:
                wait = self.pause_until - self.clock()
            if self.down or self.clock() + max(0.0, wait) >= self.deadline:
                return None
            if wait > 0:
                self.sleep(wait)
            t0 = self.clock()
            status, text, err = 200, None, ""
            try:
                text = self._post(prompt, timeout=max(5, min(60, int(self.deadline - t0))))
            except urllib.error.HTTPError as e:
                status = e.code
            except Exception as e:  # 시간 초과·연결 끊김(0, 다시 묻는다) / 모양이 다른 답(-1, 다시 묻지 않는다)
                status = -1 if isinstance(e, (KeyError, IndexError, TypeError, ValueError)) else 0
                err = type(e).__name__
            with self.lock:
                self.calls += 1
                self.seconds += self.clock() - t0
                if status == 200:
                    self.fails_in_row = 0
                    return text
                self.errors.append(f"HTTP {status}" if status > 0 else err)
                self.fails_in_row += 1
                if status in STOP_STATUS or self.fails_in_row >= DOWN_AFTER:
                    self.down = True
                    return None
                if status not in RETRY_STATUS:
                    return None          # 400·모양이 다른 답: 다시 물어도 같다
                self.pause_until = max(self.pause_until, self.clock() + 10 * (2 ** attempt))
        return None


def translate_one(gemma, title):
    """한국어 제목 → (영어 제목, 깃발, 쓴 프롬프트) 또는 None. 형식 검사에 걸리면 retry 판으로 한 번 더 묻는다."""
    raw = gemma.ask(PROMPTS[PROMPT_ID].format(text=title))
    if raw is None:
        return None
    out, flags = clean_line(raw)
    flags = check_len(title, out, flags)
    if RETRY_ON & set(flags):
        raw2 = gemma.ask(PROMPTS[PROMPT_ID + "-retry"].format(text=title))
        if raw2 is not None:
            out2, flags2 = clean_line(raw2)
            flags2 = check_len(title, out2, flags2)
            if not (RETRY_ON & set(flags2)):
                return out2, flags2 + ["retried-ok"], PROMPT_ID + "-retry"
        flags.append("retried-still-bad")
    if not out:
        return None
    return out, flags, PROMPT_ID


def translations_for(memory, cache_path, gemma, workers=WORKERS):
    """기억에서 옮길 항목 → ({항목 id: 영어 제목}, 대상 수, 새로 옮긴 수). 새 번역은 캐시 파일에 한 줄씩 더한다.
    가장 최근 항목부터 묻는다(시간 상한에 걸려도 새 글이 먼저 옮겨지게)."""
    cache = load_cache(cache_path)
    targets = [m for m in memory if L.needs_translation(m)]
    out, todo = {}, {}
    for m in targets:
        title = (m.get("title") or "").strip()
        rec = cache.get(cache_key(PROMPT_ID, title))
        if rec:
            out[m["id"]] = rec["out"]
        else:
            todo.setdefault(title, []).append(m)
    new = 0
    if todo and gemma is not None:
        order = sorted(todo, key=lambda t: max(L.item_time(m) or 0 for m in todo[t]), reverse=True)
        lock = threading.Lock()
        with open(cache_path, "a", encoding="utf-8", newline="\n") as fh, \
                concurrent.futures.ThreadPoolExecutor(max_workers=max(1, min(2, workers))) as ex:
            for title, got in zip(order, ex.map(lambda t: translate_one(gemma, t), order)):
                if got is None:
                    continue
                text, flags, used = got
                rec = {"key": cache_key(PROMPT_ID, title), "prompt": used, "id": todo[title][0]["id"], "src": title,
                       "out": text, "flags": flags, "at": now_kst().isoformat(timespec="seconds")}
                with lock:
                    fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
                    fh.flush()
                new += 1
                for m in todo[title]:
                    out[m["id"]] = text
    return out, len(targets), new


def gemma_from_env(deadline):
    """→ Gemma 또는 None(설정 없음). 값은 찍지 않는다."""
    base, key, model = (setting(k) for k in ("LLM_BASE_URL", "LLM_API_KEY", "LLM_MODEL"))
    if not (base and key and model):
        return None
    return Gemma(base, key, model, deadline)


# ---------------------------------------------------------------- 판정용 쌍 목록


def kind_label(kind):
    return KIND_LABEL.get(kind, "열쇠")


def seen_pairs(path):
    """pairs-to-judge.csv 에 이미 있는 (idA, idB). 파일이 없으면 빈 집합."""
    path = Path(path)
    if not path.exists():
        return set()
    with open(path, encoding="utf-8-sig", newline="") as f:
        return {(r["idA"], r["idB"]) for r in csv.DictReader(f) if r.get("idA") and r.get("idB")}


def new_pair_rows(res, by_id, translations, seen, at):
    """이번 회차 연결 가운데 처음 본 쌍 → csv 줄 목록. 한 쌍은 한 번만(열쇠가 여럿이어도 처음 것)."""
    rows, done = [], set(seen)
    for i, j, kind, score in res.edges:
        a, b = sorted((res.ids[i], res.ids[j]))
        if (a, b) in done:
            continue
        done.add((a, b))
        A, B = by_id[a], by_id[b]
        moved = " / ".join(translations[x] for x in (a, b) if x in translations)
        rows.append({"시각": at, "종류": kind_label(kind), "세부": kind, "점수": score,
                     "제목A": A.get("title") or "", "제목B": B.get("title") or "", "옮긴 제목": moved,
                     "주소A": A.get("url") or A.get("discussUrl") or "", "주소B": B.get("url") or B.get("discussUrl") or "",
                     "판정": "", "idA": a, "idB": b})
    return rows


def append_pairs(path, rows):
    path = Path(path)
    new_file = not path.exists()
    with open(path, "a", encoding="utf-8-sig" if new_file else "utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=PAIR_FIELDS)
        if new_file:
            w.writeheader()
        w.writerows(rows)


# ---------------------------------------------------------------- 한 회차


def run_once(out_dir, feed=None, gemma="env", budget=BUDGET_S, now=None, clock=time.monotonic):
    """한 회차 → (기록 사전, 찍을 한 줄). 예외는 기록의 errors 에 남기고 밖으로 내보내지 않는다."""
    t0 = clock()
    now = now or now_kst()
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    rec = {"at": now.isoformat(timespec="seconds"), "status": "ok", "errors": []}
    if switched_off():
        return None, "LINKS_SHADOW=off 라 쉼"
    try:
        started, ends = shadow_window(out_dir, now)
    except Exception as e:
        return None, f"{STATE_NAME} 을 읽지 못해 건너뜀({type(e).__name__})"
    if now >= ends:
        return None, f"그림자 운행 끝남({started:%m-%d %H:%M} 부터 {SHADOW_DAYS}일). 다시 하려면 {STATE_NAME} 을 지운다"
    rec["shadowEnds"] = ends.isoformat(timespec="minutes")
    try:
        if feed is None:
            feed = fetch_feed()
        items = feed_items(feed)
        now_iso = feed.get("generatedAt") or rec["at"]
        rec.update(feedGeneratedAt=now_iso, feedItems=len(items))
        mem_path = out_dir / L.MEMORY_NAME
        memory = L.merge_memory(load_memory(mem_path), items, now_iso)
        rec["memoryItems"] = len(memory)

        if gemma == "env":
            gemma = gemma_from_env(t0 + budget - LINK_RESERVE_S)
            if gemma is None:
                rec["errors"].append("Gemma 설정 없음(.env LLM_*)")
        try:
            translations, n_targets, n_new = translations_for(memory, out_dir / CACHE_NAME, gemma)
        except Exception as e:   # 번역이 깨져도 주소·열쇠 연결은 낸다
            rec["errors"].append(f"번역 실패: {type(e).__name__}")
            translations, n_targets, n_new = {}, sum(1 for m in memory if L.needs_translation(m)), 0
        rec.update(koreanItems=n_targets, translatedItems=len(translations), newTranslations=n_new,
                   gemmaCalls=gemma.calls if gemma else 0, gemmaSeconds=round(gemma.seconds, 1) if gemma else 0.0,
                   gemmaErrors=len(gemma.errors) if gemma else 0)
        if gemma and gemma.errors:
            kinds = sorted(set(gemma.errors))
            rec["errors"].append("Gemma: " + ", ".join(f"{k}×{gemma.errors.count(k)}" for k in kinds))
            if gemma.down:
                rec["errors"].append("Gemma 이번 회차 중단(연속 실패·설정 문제)")

        by_id = {m["id"]: m for m in memory}
        res = L.link_items(memory, L.SHADOW_CONFIG, translations=translations)
        links = L.build_links(memory, feed_ids={x["id"] for x in items}, feed_generated_at=now_iso,
                              generated_at=rec["at"], cfg=L.SHADOW_CONFIG, result=res)
        by_kind = {"주소": 0, "열쇠": 0, "번역": 0}
        pairs = set()
        for i, j, kind, _ in res.edges:
            p = tuple(sorted((res.ids[i], res.ids[j])))
            if p not in pairs:
                pairs.add(p)
                by_kind[kind_label(kind)] += 1
        rec.update(links=len(pairs), byKind=by_kind, stories=len(links["stories"]))

        write_atomic(mem_path, L.dump_memory(memory, now_iso))
        write_atomic(out_dir / L.LINKS_NAME, L.dumps(links))
        pairs_path = out_dir / PAIRS_NAME
        try:
            rows = new_pair_rows(res, by_id, translations, seen_pairs(pairs_path), rec["at"])
            append_pairs(pairs_path, rows)
            new_kind = {"주소": 0, "열쇠": 0, "번역": 0}
            for r in rows:
                new_kind[r["종류"]] += 1
            rec.update(newPairs=len(rows), newByKind=new_kind, judgePairsTotal=len(seen_pairs(pairs_path)))
        except Exception as e:   # 표를 열어 둔 채 잠겨 있어도 다음 회차에 다시 '처음 본 쌍'으로 잡힌다
            rec["errors"].append(f"{PAIRS_NAME} 쓰기 실패: {type(e).__name__}")
    except Exception as e:
        rec["status"] = "error"
        rec["errors"].append(f"{type(e).__name__}: {str(e)[:160]}")
    rec["seconds"] = round(clock() - t0, 1)
    try:
        with open(out_dir / RUNS_NAME, "a", encoding="utf-8", newline="\n") as f:
            f.write(json.dumps(rec, ensure_ascii=False) + "\n")
    except OSError as e:
        rec["errors"].append(f"{RUNS_NAME} 쓰기 실패: {type(e).__name__}")
    return rec, summary(rec)


def summary(rec):
    if rec["status"] != "ok":
        return f"실패: {'; '.join(rec['errors'])[:300]} ({rec['seconds']}초)"
    k = rec["byKind"]
    line = (f"항목 {rec['feedItems']}(기억 {rec['memoryItems']}) · 연결 {rec['links']}"
            f"(주소 {k['주소']}·열쇠 {k['열쇠']}·번역 {k['번역']}) · 새 쌍 {rec.get('newPairs', '?')}"
            f"(누적 {rec.get('judgePairsTotal', '?')}) · 번역 {rec['translatedItems']}/{rec['koreanItems']}"
            f"(새로 {rec['newTranslations']}) · Gemma {rec['gemmaCalls']}번 {rec['gemmaSeconds']}초 · {rec['seconds']}초")
    if rec["errors"]:
        line += " · 오류: " + "; ".join(rec["errors"])[:200]
    return line


JUDGE_OK, JUDGE_BAD = ("1", "o", "y", "맞음"), ("0", "x", "n", "틀림")


def wilson_low(k, n, z=1.96):
    if not n:
        return None
    p = k / n
    return (p + z * z / (2 * n) - z * ((p * (1 - p) + z * z / (4 * n)) / n) ** 0.5) / (1 + z * z / n)


def report(out_dir):
    """판정 칸과 회차 기록을 세어 사람이 읽을 글로."""
    out_dir = Path(out_dir)
    lines = []
    rows = []
    path = out_dir / PAIRS_NAME
    if path.exists():
        with open(path, encoding="utf-8-sig", newline="") as f:
            rows = list(csv.DictReader(f))
    groups = {"전체": rows}
    for k in ("주소", "열쇠", "번역"):
        groups[k] = [r for r in rows if r.get("종류") == k]
    lines.append("종류 | 연결 | 판정함 | 맞음 | 틀림 | 틀린 비율 | 정밀도 95% 하한")
    for name, rs in groups.items():
        v = [(r.get("판정") or "").strip().lower() for r in rs]
        ok, bad = sum(x in JUDGE_OK for x in v), sum(x in JUDGE_BAD for x in v)
        n = ok + bad
        low = wilson_low(ok, n)
        lines.append(f"{name} | {len(rs)} | {n} | {ok} | {bad} | {f'{bad / n:.3f}' if n else '-'} | "
                     f"{f'{low:.3f}' if low is not None else '-'}")
    runs = []
    rpath = out_dir / RUNS_NAME
    if rpath.exists():
        for x in rpath.read_text(encoding="utf-8").splitlines():
            try:
                runs.append(json.loads(x))
            except ValueError:
                continue
    if runs:
        ok_runs = [r for r in runs if r.get("status") == "ok"]
        lines.append(f"회차 {len(runs)}(실패 {len(runs) - len(ok_runs)}, 오류 남긴 회차 {sum(1 for r in runs if r.get('errors'))}) · "
                     f"{runs[0]['at'][:16]} ~ {runs[-1]['at'][:16]} · Gemma {sum(r.get('gemmaCalls', 0) for r in runs)}번 "
                     f"{sum(r.get('gemmaSeconds', 0) for r in runs):.0f}초 · 회차 평균 "
                     f"{sum(r.get('seconds', 0) for r in runs) / len(runs):.1f}초(최대 {max(r.get('seconds', 0) for r in runs)}초) · "
                     f"기억 마지막 {ok_runs[-1].get('memoryItems') if ok_runs else '-'}개")
    lines.append("목표: 판정 150쌍 이상에서 틀린 비율 0.05 이하(정밀도 하한 0.90). 판정 칸: 맞으면 1, 틀리면 0.")
    return "\n".join(lines)


def main(argv=None):
    ap = argparse.ArgumentParser(description="같은 소식 잇기 그림자 운행(이 PC 에만 기록)")
    ap.add_argument("--feed", help="feed.json 파일(없으면 공개 주소에서 받음)")
    ap.add_argument("--out", default=str(OUT_DIR), help="기록 폴더")
    ap.add_argument("--no-gemma", action="store_true", help="번역하지 않음(캐시에 있는 번역은 씀)")
    ap.add_argument("--budget", type=int, default=BUDGET_S, help="한 회차 시간 상한(초)")
    ap.add_argument("--report", action="store_true", help="판정 집계만 찍는다(회차를 돌리지 않음)")
    a = ap.parse_args(argv)
    if a.report:
        print(report(a.out))
        return 0
    feed = None
    if a.feed:
        with open(a.feed, encoding="utf-8") as f:
            feed = json.load(f)
    rec, line = run_once(a.out, feed=feed, gemma=None if a.no_gemma else "env", budget=a.budget)
    print(line)
    return 0 if rec is None or rec["status"] == "ok" else 1


if __name__ == "__main__":
    sys.exit(main())
