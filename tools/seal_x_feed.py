"""앱 '소식' 탭 X 구간용 피드(x-feed.json)를 봉인(AES-256-GCM)해 공개 gh-pages 의 x/feed.json 에 올린다. 앱만 열쇠로 푼다.

    python -X utf8 tools/seal_x_feed.py              # 아직 안 올린 새 것이면 봉인해 올림(같은 내용을 이미 올렸으면 건너뜀)
    python -X utf8 tools/seal_x_feed.py --dry-run    # 봉인·되풀기 검증만(올리지 않고 올린 기록도 고치지 않음)
    python -X utf8 tools/seal_x_feed.py --force      # 같은 내용이어도 다시 올림

cryptography 는 브리핑 전용 가상 환경(%LOCALAPPDATA%\\trend-radar\\briefing-venv, tools/requirements-briefing.txt)에만 있다.
매시간 작업(tools/tick.py, 시스템 파이썬)은 이 모듈의 pending() 만 쓰고(표준 라이브러리만), 올릴 것이 있으면 그 가상 환경의
파이썬으로 이 파일을 돌린다.

형식 계약(앱 쪽 풀기 코드와 똑같이 따른다. 바꾸면 두 쪽과 시험 벡터를 함께 바꾼다):
- 공개 주소 https://didgmltmd.github.io/trend-radar/x/feed.json (gh-pages 경로 x/feed.json).
- 파일 내용(UTF-8 JSON) {"v": 1, "alg": "A256GCM", "data": "<표준 base64(패딩 포함): nonce 12바이트 || 암호문 || 태그 16바이트>"}.
  시각·개수 같은 평문 정보는 다른 칸에도 커밋 메시지에도 넣지 않는다.
- AES-256-GCM. nonce 는 매번 os.urandom(12), AAD 는 ASCII 바이트 "trend-radar/x-feed/v1".
- 평문은 x-feed.json 파일의 UTF-8 바이트 그대로(앱이 XFeed 로 읽는 모양, 다시 직렬화하지 않는다).
- 열쇠는 base64 문자열(앞뒤 공백·줄바꿈만 잘라서 해석). 풀면 정확히 32바이트여야 한다. 환경 변수 X_FEED_KEY, 없으면 저장소
  .env(커밋 안 함). 같은 값이 저장소 비밀값 X_FEED_KEY 에도 있다(앱 빌드가 쓴다). 값은 찍지도 기록하지도 않는다.
  빌드된 앱의 Info.plist(XFeedKey)에는 평문으로 들어가므로 열쇠가 든 빌드는 내부 테스터 밖으로 나누지 않는다(외부에는 열쇠 없는 나눔용 빌드만). 열쇠가 새면
  gh-pages 기록에 남은 지난 봉인본도 모두 풀린다(열쇠를 바꿔도 지난 것은 지켜지지 않는다).
- 시험 벡터 tools/tests/fixtures/x-feed-seal-vector.json(시험용 고정 열쇠·nonce, 진짜 열쇠 아님). 배치는 CryptoKit 의
  AES.GCM.SealedBox(combined:) 와 같다. 다시 만들기: python -X utf8 tools/tests/make_seal_vector.py

입력 검사(허용 목록): UTF-8 JSON 객체이고 맨 위 칸이 정확히 generatedAt·window·count·items, window 는 hours·from·to 안의
칸만 든 객체, 항목은 id·url·authorName·handle·createdAt·summary·likes·reposts·links 안의 칸만 든 객체(글자 id 필수)여야 한다.
수집기(private/x_collect.py)가 x-serve 로 내보낼 때 거는 검사(feed_is_public)와 같은 규칙이라, 모르는 칸(원문이 든 새 칸일 수
있다)이 하나라도 있으면 올리지 않는다. X 원문이 든 이 PC 전용 파일(하루 파일·브리핑 입력: posts·top·listId·note 칸,
"visibility": "local-only", 항목의 text 칸)을 잘못 가리켰으면 그 까닭을 말하고 올리지 않는다(원칙 9).
올리기 전에 올릴 글을 그대로 되풀어 평문과 같은지 본다.
올린 기록(%LOCALAPPDATA%\\trend-radar\\x-feed-sealed.json)에는 평문의 sha256, 열쇠 확인값(열쇠에서 뽑은 짧은 해시. 열쇠를 바꾸면
같은 평문도 다시 올리려고), 올린 경로·시각만 둔다. 평문은 저장하지 않는다.
종료 코드: 0 올림·건너뜀·dry-run 통과. 1 입력 문제, 2 열쇠 문제, 3 봉인·되풀기 문제(cryptography 없음 포함), 4 올리기 실패
— 1~4 는 올리지 않았다(4 는 올렸는지 모를 수 있지만 기록을 남기지 않아 다음에 다시 올린다).
"""

import argparse
import base64
import binascii
import datetime as dt
import hashlib
import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import local_env  # noqa: E402
from pages import put  # noqa: E402

VERSION = 1
ALG = "A256GCM"
AAD = b"trend-radar/x-feed/v1"
KEY_NAME = "X_FEED_KEY"
KEY_LEN, NONCE_LEN, TAG_LEN = 32, 12, 16
PAGES_PATH = "x/feed.json"
PUBLIC_URL = "https://didgmltmd.github.io/trend-radar/" + PAGES_PATH
COMMIT_MESSAGE = "data: X 피드(봉인)"   # 시각·개수 같은 평문 정보를 넣지 않는다
KEY_CHECK_LABEL = b"trend-radar/x-feed/key-check\x00"
KST = dt.timezone(dt.timedelta(hours=9))
LOCAL_DIR = Path(os.environ.get("LOCALAPPDATA") or Path.home()) / "trend-radar"
SOURCE = LOCAL_DIR / "x" / "x-feed.json"   # private/x_collect.py 가 쓰는 앱용 피드(원문 없음)
STATE = LOCAL_DIR / "x-feed-sealed.json"
ENV_FILE = local_env.ENV_FILE

# 앱용 피드에 둘 수 있는 칸(허용 목록). 수집기가 x-serve 로 내보낼 때 거는 검사(SERVE_FEED_KEYS·FEED_KEYS·SERVE_FORBIDDEN)와
# 같아야 한다. 그쪽 칸을 바꾸면 여기도 함께 바꾼다(시험 test_allowlist_matches_collector 가 같은지 본다).
FEED_TOP_KEYS = frozenset(("generatedAt", "window", "count", "items"))
FEED_ITEM_KEYS = frozenset(("id", "url", "authorName", "handle", "createdAt", "summary", "likes", "reposts", "links"))
FEED_WINDOW_KEYS = frozenset(("hours", "from", "to"))
# X 원문이 든 이 PC 전용 파일(하루 파일·브리핑 입력)에만 있는 칸. 허용 목록 밖이라 어차피 막히지만 까닭을 분명히 말한다.
LOCAL_ONLY_KEYS = frozenset(("text", "listId", "visibility", "note", "posts", "top"))

EXIT_OK, EXIT_INPUT, EXIT_KEY, EXIT_SEAL, EXIT_UPLOAD = 0, 1, 2, 3, 4


class SealError(Exception):
    """올리지 않고 끝낼 문제. 문구에 열쇠·평문을 넣지 않는다."""

    def __init__(self, message, code=EXIT_SEAL):
        super().__init__(message)
        self.code = code


# ---------------------------------------------------------------- 열쇠


def load_key(env_file=None):
    """열쇠 base64 문자열(환경 변수 X_FEED_KEY, 없으면 .env). 없으면 SealError(EXIT_KEY)."""
    value = local_env.setting(KEY_NAME, env_file or ENV_FILE)
    if not value.strip():
        raise SealError(f"열쇠 {KEY_NAME} 가 없음(환경 변수나 저장소 .env 에 둔다)", EXIT_KEY)
    return value


def parse_key(key_b64):
    """base64 열쇠 → 32바이트. 앞뒤 공백·줄바꿈만 자르고 표준 base64(패딩 포함)로 푼다. 틀리면 SealError(EXIT_KEY)."""
    if not isinstance(key_b64, str) or not key_b64.strip():
        raise SealError(f"열쇠 {KEY_NAME} 가 비어 있음", EXIT_KEY)
    try:
        key = base64.b64decode(key_b64.strip(), validate=True)
    except (binascii.Error, ValueError):
        raise SealError(f"열쇠 {KEY_NAME} 가 표준 base64(패딩 포함)가 아님", EXIT_KEY) from None
    if len(key) != KEY_LEN:
        raise SealError(f"열쇠 {KEY_NAME} 를 풀면 {len(key)}바이트라 쓸 수 없음(정확히 {KEY_LEN}바이트여야 함)", EXIT_KEY)
    return key


def key_check(key):
    """열쇠 확인값(열쇠를 되찾을 수 없는 짧은 해시). 올린 기록에 두어 열쇠를 바꾸면 다시 올린다."""
    return hashlib.sha256(KEY_CHECK_LABEL + key).hexdigest()[:16]


# ---------------------------------------------------------------- 봉인·풀기(cryptography)


def _aesgcm(key):
    try:
        from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    except ImportError:
        raise SealError("cryptography 가 없음 — 브리핑 전용 가상 환경(%LOCALAPPDATA%\\trend-radar\\briefing-venv)의 "
                        "파이썬으로 돌린다(tools/requirements-briefing.txt)", EXIT_SEAL) from None
    return AESGCM(key)


def seal(plain_bytes, key_b64, nonce=None):
    """평문 바이트 → 계약 모양 {"v", "alg", "data"}. nonce 는 시험 벡터용이다(기본은 매번 os.urandom(12)).
    같은 열쇠로 같은 nonce 를 두 번 쓰면 GCM 이 깨지므로 실제 봉인에서는 넘기지 않는다."""
    if not isinstance(plain_bytes, (bytes, bytearray)):
        raise TypeError("평문은 바이트여야 한다")
    key = parse_key(key_b64)
    nonce = os.urandom(NONCE_LEN) if nonce is None else bytes(nonce)
    if len(nonce) != NONCE_LEN:
        raise ValueError(f"nonce 는 {NONCE_LEN}바이트여야 한다")
    sealed = _aesgcm(key).encrypt(nonce, bytes(plain_bytes), AAD)   # 암호문 || 태그 16바이트
    return {"v": VERSION, "alg": ALG, "data": base64.b64encode(nonce + sealed).decode("ascii")}


def open_sealed(obj, key_b64):
    """계약 모양 dict → 평문 바이트(시험·올리기 전 검증용). 모양이 다르거나 열쇠·내용이 맞지 않으면 SealError."""
    key = parse_key(key_b64)
    if not isinstance(obj, dict) or set(obj) != {"v", "alg", "data"}:
        raise SealError("봉인 모양이 계약({v, alg, data})과 다름")
    if type(obj["v"]) is not int or obj["v"] != VERSION or obj["alg"] != ALG:
        raise SealError(f"봉인 판·방식이 v={VERSION}, alg={ALG} 가 아님")
    if not isinstance(obj["data"], str):
        raise SealError("봉인 data 가 글이 아님")
    try:
        raw = base64.b64decode(obj["data"], validate=True)
    except (binascii.Error, ValueError):
        raise SealError("봉인 data 가 표준 base64(패딩 포함)가 아님") from None
    if len(raw) < NONCE_LEN + TAG_LEN:
        raise SealError("봉인 data 가 nonce·태그보다 짧음")
    aead = _aesgcm(key)   # cryptography 가 없으면 여기서 SealError
    from cryptography.exceptions import InvalidTag
    try:
        return aead.decrypt(raw[:NONCE_LEN], raw[NONCE_LEN:], AAD)
    except InvalidTag:
        raise SealError("봉인을 풀지 못함(열쇠가 다르거나 nonce·암호문·태그·AAD 가 바뀜)") from None


def to_text(obj):
    """올릴 파일 내용(UTF-8 JSON, 칸 순서 v·alg·data)."""
    return json.dumps(obj, separators=(",", ":"))


# ---------------------------------------------------------------- 입력 검사·올린 기록


def _names(keys):
    """칸 이름만 늘어놓는다(값은 넣지 않는다). 길면 줄인다."""
    names = sorted(str(k)[:30] for k in keys)
    return ", ".join(names[:6]) + (f" 외 {len(names) - 6}개" if len(names) > 6 else "")


def check_feed(plain_bytes):
    """x-feed.json 바이트가 앱용 피드인지 허용 목록으로 본다. → (항목 수, generatedAt). 아니면 SealError(EXIT_INPUT).
    맨 위 칸은 정확히 FEED_TOP_KEYS, window 칸은 FEED_WINDOW_KEYS 안, 항목 칸은 FEED_ITEM_KEYS 안(글자 id 필수)이어야 하고
    모르는 칸이 하나라도 있으면 막는다. 문구에는 칸 이름만 넣고 값은 넣지 않는다."""
    try:
        doc = json.loads(bytes(plain_bytes).decode("utf-8"))
    except UnicodeDecodeError:
        raise SealError("입력이 UTF-8 이 아님", EXIT_INPUT) from None
    except ValueError:
        raise SealError("입력이 JSON 이 아님", EXIT_INPUT) from None
    if not isinstance(doc, dict):
        raise SealError("입력이 JSON 객체가 아님", EXIT_INPUT)
    items = doc.get("items")
    item_keys = set().union(*(x for x in items if isinstance(x, dict))) if isinstance(items, list) else set()
    # 원칙 9: X 원문이 든 이 PC 전용 파일(하루 파일·브리핑 입력)을 잘못 가리켰으면 봉인해도 올리지 않는다
    if doc.get("visibility") == "local-only" or (set(doc) | item_keys) & LOCAL_ONLY_KEYS:
        raise SealError("X 원문이 든 이 PC 전용 파일로 보임(앱용 x-feed.json 만 올린다)", EXIT_INPUT)
    if not isinstance(items, list):
        raise SealError("입력에 items 목록이 없음", EXIT_INPUT)
    if set(doc) != FEED_TOP_KEYS:
        extra, missing = set(doc) - FEED_TOP_KEYS, FEED_TOP_KEYS - set(doc)
        parts = ([f"모르는 칸 {_names(extra)}"] if extra else []) + ([f"빠진 칸 {_names(missing)}"] if missing else [])
        raise SealError(f"맨 위 칸이 앱용 피드와 다름({'; '.join(parts)})", EXIT_INPUT)
    window = doc["window"]
    if not isinstance(window, dict) or not set(window) <= FEED_WINDOW_KEYS:
        detail = _names(set(window) - FEED_WINDOW_KEYS) if isinstance(window, dict) else "객체가 아님"
        raise SealError(f"window 가 앱용 모양이 아님({detail})", EXIT_INPUT)
    if any(not isinstance(x, dict) or not isinstance(x.get("id"), str) for x in items):
        raise SealError("items 에 객체가 아니거나 글자 id 가 없는 항목이 있음(앱이 읽지 못함)", EXIT_INPUT)
    unknown = item_keys - FEED_ITEM_KEYS
    if unknown:
        raise SealError(f"items 항목에 앱용 피드에 없는 칸이 있음({_names(unknown)})", EXIT_INPUT)
    generated = doc.get("generatedAt")
    return len(items), generated if isinstance(generated, str) else None


def read_state(path=None):
    """올린 기록 dict. 없거나 깨졌으면 {}(다시 올린다. 비용 없음)."""
    try:
        state = json.loads(Path(path or STATE).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return state if isinstance(state, dict) else {}


def write_state(path, plain_bytes, key):
    """평문 해시·열쇠 확인값·경로·시각만 원자적으로 쓴다(평문은 저장하지 않는다)."""
    path = Path(path or STATE)
    path.parent.mkdir(parents=True, exist_ok=True)
    state = {"plainSha256": hashlib.sha256(bytes(plain_bytes)).hexdigest(), "keyCheck": key_check(key),
             "path": PAGES_PATH, "uploadedAt": dt.datetime.now(KST).isoformat(timespec="seconds")}
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(json.dumps(state, ensure_ascii=False, indent=1), encoding="utf-8", newline="\n")
    os.replace(tmp, path)


def upload_reason(plain_bytes, key, state):
    """올릴 까닭 또는 None(같은 평문을 같은 열쇠로 같은 경로에 이미 올림). key 가 None 이면 열쇠는 견주지 않는다."""
    if not state.get("plainSha256"):
        return "올린 기록 없음"
    if state.get("path") != PAGES_PATH:
        return "올린 경로가 바뀜"
    if state["plainSha256"] != hashlib.sha256(bytes(plain_bytes)).hexdigest():
        return "새 x-feed.json"
    if key is not None and state.get("keyCheck") != key_check(key):
        return "열쇠가 바뀜"
    return None


def pending(source=None, state_path=None, env_file=None):
    """매시간 작업용(표준 라이브러리만, cryptography 없이): 아직 안 올린 x-feed.json 이 있으면 그 까닭, 없으면 None
    (입력 파일이 없거나 이미 올림). 열쇠를 읽지 못하면(없음·틀림) 평문만 견준다(봉인할 때 열쇠 문제를 분명히 알린다)."""
    source = Path(source or SOURCE)
    try:
        plain = source.read_bytes()
    except FileNotFoundError:
        return None
    except OSError as e:
        return f"x-feed.json 을 읽지 못함({type(e).__name__})"
    try:
        key = parse_key(load_key(env_file))
    except SealError:
        key = None
    return upload_reason(plain, key, read_state(state_path))


# ---------------------------------------------------------------- 진입점


def seal_and_upload(src, state_path, dry_run=False, force=False):
    """→ 기록할 한 줄. 문제가 있으면 SealError(올리지 않음)."""
    src = Path(src)
    try:
        plain = src.read_bytes()
    except FileNotFoundError:
        raise SealError(f"입력 파일이 없음({src})", EXIT_INPUT) from None
    except OSError as e:
        raise SealError(f"입력 파일을 읽지 못함({src}, {type(e).__name__})", EXIT_INPUT) from None
    count, generated = check_feed(plain)
    key_b64 = load_key()
    key = parse_key(key_b64)
    state = read_state(state_path)
    reason = "--force" if force else upload_reason(plain, key, state)
    if reason is None and not dry_run:
        return f"X 피드 그대로: 같은 내용을 이미 올림({state.get('uploadedAt') or '시각 모름'})"

    text = to_text(seal(plain, key_b64))
    if open_sealed(json.loads(text), key_b64) != plain:   # 올릴 글 그대로 되풀어 본다
        raise SealError("봉인한 것을 되풀어 보니 평문과 달라 올리지 않음")
    info = (f"평문 {len(plain):,}바이트 · 항목 {count}개 · 만든 때 {generated or '모름'} · "
            f"봉인 {len(text.encode('utf-8')):,}바이트")
    if dry_run:
        would = f"실제로는 올림({reason})" if reason else "실제로는 건너뜀(같은 내용을 이미 올림)"
        return f"X 피드 dry-run: {info} · 되풀기 일치 · 올리지 않음, {would}"
    try:
        put(PAGES_PATH, text, COMMIT_MESSAGE)
    except (OSError, RuntimeError) as e:
        raise SealError(f"gh-pages 올리기 실패: {str(e)[:200]}", EXIT_UPLOAD) from None
    write_state(state_path, plain, key)
    return f"X 피드 봉인해 올림({reason}): {info} → {PAGES_PATH}"


def main(argv=None):
    ap = argparse.ArgumentParser(description="앱용 X 피드를 봉인(AES-256-GCM)해 gh-pages x/feed.json 에 올린다")
    ap.add_argument("--in", dest="src", default=str(SOURCE), help="앱용 x-feed.json(기본 %(default)s)")
    ap.add_argument("--state", default=str(STATE), help="올린 기록(평문 해시만, 기본 %(default)s)")
    ap.add_argument("--dry-run", action="store_true", help="봉인·되풀기 검증만 하고 올리지 않는다")
    ap.add_argument("--force", action="store_true", help="같은 내용을 이미 올렸어도 다시 올린다")
    a = ap.parse_args(argv)
    try:
        print(seal_and_upload(a.src, a.state, dry_run=a.dry_run, force=a.force))
    except SealError as e:
        print(f"실패(올리지 않음): {e}")
        return e.code
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
