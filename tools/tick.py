"""이 PC의 매시간 작업. 작업 스케줄러 'trend-radar 매시간'이 매시 30분에 돌린다(tools/register_task.ps1).

0. 아침 X 입력: 08:30 실행에서 한 번만 이 PC 전용 선택 입력 도구(private/, gitignore, 없으면 건너뜀)를 돌려 앱용 X 피드와
   브리핑 입력(x-briefing-input.json, local-only)을 새로 만든다. 실패하거나 사람 확인이 필요해 멈춰도(종료 코드 1·2)
   다음 단계로 간다. 화면 출력(계정 이름이 섞임)은 기록하지 않고 종료 코드와 collect.log 의 마지막 줄(원문·계정 이름
   없음)만 남긴다.
   앱용 X 피드: 매 실행(08:30 실행은 X 수집 바로 뒤) 아직 안 올린 새 x-feed.json 이 있으면(평문 해시·열쇠 확인값을 올린
   기록과 견줌, 표준 라이브러리만) 브리핑 전용 가상 환경의 파이썬으로 tools/seal_x_feed.py 를 돌려 봉인(AES-256-GCM)해
   gh-pages x/feed.json 에 올린다(시스템 파이썬에는 cryptography 가 없다). 가상 환경이 없으면 건너뛰고 한 줄 남긴다.
   실패해도 다음 단계로 간다.
1. 아침 브리핑: 이 PC 가 만든다.
   - 오늘(한국 시각) 브리핑이 gh-pages 에 있고 briefing_api.py 가 만든 판(sourceHash 가 sourceHash 를 뺀 JSON 의 해시와
     같음)이면 보관함 D:\\orca\\vault\\_work\\briefing\\날짜.md 로 사람이 읽기 좋은 마크다운 사본을 남긴다. 같은 날 Orca
     자동 실행이 쓴 파일이 있으면 덮지 않고 날짜-api.md 로 쓴다. 보관함 md 에서 만든 판(publish_briefing.py)이면 사본을
     쓰지 않는다. latest.json 이 오늘보다 옛 날짜면(올리다 latest 만 실패) 오늘 것으로 맞춘다.
   - 없고 08:25 가 지났으면(실제로는 08:30 실행부터) tools/briefing_api.py 를 이 PC 에서 돌려(X 입력 포함) 공개까지 한다.
     브리핑 전용 가상 환경(%LOCALAPPDATA%\\trend-radar\\briefing-venv, 잠금 파일로 설치)의 파이썬을 쓰고, 응답 기록
     (X 원문이 들어감, local-only)은 %LOCALAPPDATA%\\trend-radar\\briefing-runs 에만 남긴다(30일).
   - 검사는 통과했는데 올리기만 실패했으면(종료 코드 4) 다음 시간부터 briefing-runs 의 briefing-날짜.json 을 API 없이
     다시 올린다(날짜·해시·개인 맥락을 다시 보고). 그래도 안 되면 아래 받침으로 간다.
   - 하루 API 실행 상한: 이 PC 실행과 Actions 실행 가운데 하나라도 API 를 쓰고(종료 코드가 3이 아님) 끝났는데 브리핑이
     없으면 같은 날 다시 만들지 않는다. API 를 쓰기 전에 실패했으면(종료 코드 3: 가상 환경·키 없음 등) 다음 시간에 한 번 더
     해 본다(이 PC 실행 하루 2번까지). 실행 기록(tick-state.json)은 원자적으로 쓰고, 있는데 읽지 못하거나 깨졌으면 '아직
     안 만듦'으로 치지 않고 그 시간의 X 수집·브리핑을 건너뛴다.
   - 이 PC 경로가 실패하면 보관함에 그날 Orca 브리핑이 있을 때 그것을 tools/publish_briefing.py 로 대신 올린다(개인 맥락
     검사를 거친다).
   - Actions '아침 브리핑'(briefing.yml) 직접 실행은 이 PC 경로가 API 를 쓰기 전에 실패했고, 09:40 이 지나도 보관함 Orca
     브리핑이 없을 때만 한다(하루 2번까지, 오늘 실행이 이미 API 를 쓰고 끝났으면 하지 않음).
   - gh-pages 를 확인하지 못하면(네트워크 등) '없음'으로 치지 않고 이번 시간은 건너뛴다.
2. feed.json이 3시간 넘게 묵었으면 Actions '트렌드 수집'을 직접 실행한다.
   GitHub 예약 실행은 늦거나 건너뛸 때가 있어서, 이 PC가 켜져 있는 동안은 여기서 받친다.
   이어서 '같은 소식 잇기' 그림자 운행(tools/links_shadow.py)을 따로 띄운 파이썬으로 한 번 돌린다(상한 3분). 결과는 이 PC
   (%LOCALAPPDATA%\\trend-radar\\links-shadow)에만 쓰고 아무것도 올리지 않는다. 첫 회차부터 7일이 지나면 스스로 쉬고,
   .env 의 LINKS_SHADOW=off 로 끌 수 있다. 실패·시간 초과여도 다음 단계로 가고, 남은 시간이 모자라면 건너뛴다.
3. .env에 모델 설정이 있으면 새 항목의 기술 설명을 만든다(explain).
한 단계가 실패해도 다음 단계는 돈다. 작업 스케줄러 상한(55분) 안에 끝나게 실행 전체를 50분 안으로 나눠 쓴다.
같은 PC 에서 둘이 겹쳐 돌지 않게 tick.lock 을 잡는다(손으로 돌린 실행·상한에 끊긴 뒤 남은 실행이 있으면 이번 시간은 건너뜀).
"""

import datetime as dt
import hashlib
import json
import os
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

try:
    import msvcrt
except ImportError:  # 윈도가 아닌 곳(시험 등)
    msvcrt = None
    import fcntl

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from briefing_md import MARKER_PREFIX, render  # noqa: E402
from pages import REPO, current, gh, put  # noqa: E402
from privacy import private_hits  # noqa: E402
import seal_x_feed  # noqa: E402  (pending() 만 쓴다. 봉인은 브리핑 전용 파이썬으로 따로 돌린다)

PY = sys.executable
STALE_HOURS = 2.75  # 매시간 확인이라 3시간 딱 맞을 때 놓치지 않게
KST = dt.timezone(dt.timedelta(hours=9))
BRIEFING_DIR = Path(r"D:\orca\vault\_work\briefing")
BRIEFING_WORKFLOW = "briefing.yml"
GEN_STEP = "브리핑 만들기"      # briefing.yml 의 단계 이름(바꾸면 여기도). 이 단계가 돌았으면 API 비용을 쓴 것
SECRET_STEP = "비밀값 확인"     # 여기서 실패했으면 API 를 부르기 전(비밀값 없음)
VAULT_REFUSED = 2               # publish_briefing.py 가 내용 때문에 올리지 않았을 때의 종료 코드(REFUSED)
NO_API = 3                      # briefing_api.py 가 API 요청을 하나도 보내지 않고 실패했을 때의 종료 코드(EXIT_NO_API)
UPLOAD_FAILED = 4               # briefing_api.py 가 검사는 통과했는데 올리기만 실패했을 때의 종료 코드(EXIT_UPLOAD)
LOCAL_DIR = Path(os.environ.get("LOCALAPPDATA") or Path.home()) / "trend-radar"
STATE = LOCAL_DIR / "tick-state.json"
LOCK = LOCAL_DIR / "tick.lock"
BRIEFING_PY = LOCAL_DIR / "briefing-venv" / "Scripts" / "python.exe"   # SDK 를 잠금 파일로 설치한 브리핑 전용 파이썬
RUNS_DIR = LOCAL_DIR / "briefing-runs"   # 이 PC 실행의 응답 기록·결과·출력(X 원문이 들어감, local-only)
RUNS_KEEP_DAYS = 30
X_COLLECT = HERE.parent / "private" / "x_collect.py"   # gitignore 된 이 PC 전용 선택 입력(없으면 건너뜀)
X_LOG = LOCAL_DIR / "x" / "collect.log"
MORNING_AT = dt.time(8, 25)       # 이 시각부터 이 PC 가 브리핑을 만든다(매시 30분 실행이라 08:30 부터)
X_UNTIL = dt.time(9, 25)          # X 입력은 아침 08:30 실행 한 번만. 늦게 시작한 08:30 실행까지 받는다
X_TIMEOUT = 900                   # 수집 1~3분 + 요약 최대 8분
X_FEED_SRC = seal_x_feed.SOURCE   # 앱용 X 피드(private/x_collect.py 가 씀, 원문 없음)
X_FEED_STATE = seal_x_feed.STATE  # 올린 기록(평문 해시·열쇠 확인값만)
X_FEED_ENV = seal_x_feed.ENV_FILE
X_FEED_TIMEOUT = 150              # 봉인은 1초 안. gh 두 번(각 60초 상한)
LOCAL_TIMEOUT = 2100              # 이 PC 브리핑 한 번(보통 5~15분)
LOCAL_MIN_LEFT = dt.timedelta(minutes=15)   # 이번 시간에 이만큼 안 남았으면 다음 시간에 만든다
MAX_LOCAL_PER_DAY = 2             # 이 PC 실행. 두 번째는 첫 번째가 API 를 쓰기 전에 실패했을 때만
DISPATCH_AFTER = dt.time(9, 40)   # Orca 브리핑(09:00)을 기다린 뒤에만 Actions 를 부른다
MAX_DISPATCH_PER_DAY = 2
DISPATCH_GAP = dt.timedelta(minutes=60)  # 직접 실행한 뒤 다시 실행하기까지 기다리는 시간
TICK_BUDGET = dt.timedelta(minutes=50)   # 작업 스케줄러 상한(55분) 안에서 한 번 실행에 쓰는 시간
SHADOW_TIMEOUT = 180              # 같은 소식 잇기 그림자 운행 한 번의 하드 상한(스크립트 안 상한은 150초)
SHADOW_MIN_LEFT = SHADOW_TIMEOUT + 300   # 이만큼 안 남았으면 그림자 운행을 건너뛴다(설명 단계 시간을 먼저 지킨다)


def run(args, timeout=1800):
    """명령을 돌려 → (종료 코드, 출력). 표준 오류를 표준 출력에 합쳐 나온 차례대로 받는다(따로 받아 뒤에 이어 붙이면 경고가
    '브리핑 올림' 뒤에 찍히고 마지막 줄 요약이 경고로 바뀐다). 파이썬 자식은 파이프에서 표준 출력을 모아 두었다 내보내
    차례가 뒤섞이므로 PYTHONUNBUFFERED 로 버퍼를 끈다."""
    try:
        r = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                           errors="replace", timeout=timeout, env=dict(os.environ, PYTHONUNBUFFERED="1"))
    except subprocess.TimeoutExpired:
        return 124, f"{Path(args[0]).name} 시간 초과({timeout}초)"
    except OSError as e:
        return 127, f"{Path(args[0]).name} 를 실행하지 못함: {type(e).__name__}"
    return r.returncode, (r.stdout or "").strip()


def summary_line(rows):
    """출력 줄 목록에서 결과 요약으로 쓸 마지막 줄('경고:' 로 시작하는 줄은 건너뜀, 모두 경고면 마지막 줄)."""
    return next((x for x in reversed(rows) if not x.startswith("경고:")), rows[-1] if rows else "")


def feed_age_hours():
    with urllib.request.urlopen("https://didgmltmd.github.io/trend-radar/feed.json", timeout=30) as r:
        gen = json.loads(r.read())["generatedAt"]
    return (dt.datetime.now(dt.timezone.utc) - dt.datetime.fromisoformat(gen)).total_seconds() / 3600


def left_seconds(deadline):
    return int((deadline - dt.datetime.now(KST)).total_seconds())


def take_lock():
    """같은 PC 에서 tick 이 둘 돌지 않게 LOCK 을 잠근다. 작업 스케줄러의 '이미 돌면 새로 시작하지 않음'은 스케줄러 실행끼리만
    막고, 손으로 돌린 실행이나 상한(55분)에 cmd 만 끝나고 남은 python 은 막지 못한다(둘이 같은 날 API 를 따로 쓸 수 있다).
    → 잡은 파일(프로세스가 끝날 때까지 쥐고 있으면 끝날 때 풀린다) 또는 None(다른 실행이 쥐고 있거나 잠금 파일을 열지 못함)."""
    try:
        LOCK.parent.mkdir(parents=True, exist_ok=True)
        fh = open(LOCK, "a+b")
    except OSError:
        return None
    try:
        if msvcrt:
            fh.seek(0)
            msvcrt.locking(fh.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        fh.close()
        return None
    return fh


# ---------------------------------------------------------------- 아침 X 입력

X_CODES = {0: "정상", 1: "설정·환경 문제", 2: "멈춤(사람 확인 필요, private/README.md)",
           124: "시간 초과", 127: "실행하지 못함"}


def x_step(now):
    """08:30 실행에서 한 번만 X 수집. 돌았으면 기록할 한 줄, 안 돌았으면 None."""
    if not (MORNING_AT <= now.time() < X_UNTIL) or not X_COLLECT.exists():
        return None
    today = now.date().isoformat()
    state = load_state()
    if "x" in state.get(today, {}):
        return None
    state.setdefault(today, {})["x"] = {"at": now.isoformat(timespec="minutes"), "code": None}
    save_state(state, today)   # 도중에 끊겨도 같은 날 다시 띄우지 않게 먼저 적는다
    started = dt.datetime.now().timestamp()
    code, _ = run([PY, "-X", "utf8", str(X_COLLECT)], timeout=X_TIMEOUT)   # 화면 출력은 기록하지 않는다(계정 이름)
    state = load_state()
    state.setdefault(today, {})["x"] = {"at": now.isoformat(timespec="minutes"), "code": code}
    save_state(state, today)
    line = f"종료 코드 {code}({X_CODES.get(code, '오류')})"
    try:
        if X_LOG.stat().st_mtime >= started - 1:
            tail = X_LOG.read_text(encoding="utf-8").strip().splitlines()[-1]
            line += " | " + tail[:300]
    except (OSError, IndexError):
        pass
    return line


def x_feed_step():
    """앱용 X 피드를 봉인해 gh-pages x/feed.json 에 올린다. 아직 안 올린 새 x-feed.json 이 있을 때만(매 실행 확인).
    → 기록할 한 줄 또는 None(올릴 것 없음). 봉인 출력은 평문·열쇠를 찍지 않으므로 마지막 줄을 그대로 남긴다."""
    why = seal_x_feed.pending(X_FEED_SRC, X_FEED_STATE, X_FEED_ENV)
    if why is None:
        return None
    if not BRIEFING_PY.exists():
        return f"{why}, 브리핑 전용 파이썬이 없어 건너뜀({BRIEFING_PY}, tools/requirements-briefing.txt 로 만든다)"
    code, out = run([str(BRIEFING_PY), "-X", "utf8", str(HERE / "seal_x_feed.py"), "--in", str(X_FEED_SRC),
                     "--state", str(X_FEED_STATE)], timeout=X_FEED_TIMEOUT)
    last = summary_line([x.strip() for x in out.splitlines() if x.strip()])
    return f"종료 코드 {code}: {last[:300] or '출력 없음'}"


# ---------------------------------------------------------------- 브리핑


class StateError(Exception):
    """실행 기록(tick-state.json)이 있는데 읽지 못하거나 깨짐. '아직 안 만듦'으로 치면 같은 날 API 를 다시 쓸 수 있어
    그 시간의 X 수집·브리핑을 건너뛴다(문구에는 경로·오류 종류만 넣는다)."""


def load_state():
    """하루 실행 기록. 파일이 없을 때만 빈 기록이다. 있는데 읽지 못하거나 깨졌으면 StateError(fail-closed)."""
    try:
        text = STATE.read_text(encoding="utf-8")
    except FileNotFoundError:
        return {}
    except OSError as e:
        raise StateError(f"실행 기록 {STATE} 을 읽지 못해 이번 시간은 건너뜀({type(e).__name__})")
    try:
        state = json.loads(text)
    except ValueError:
        state = None
    if not isinstance(state, dict):
        raise StateError(f"실행 기록 {STATE} 이 깨져 이번 시간은 건너뜀. 열어 보고 고친다(지우면 오늘 API 를 쓴 기록도 사라진다)")
    return state


def save_state(state, today):
    """원자적으로 쓴다(.tmp 에 쓰고 바꿔 넣기). 쓰는 도중에 읽거나 끊겨도 기록이 반쯤 남지 않는다."""
    keep = (dt.date.fromisoformat(today) - dt.timedelta(days=7)).isoformat()
    state = {k: v for k, v in state.items() if k >= keep}
    STATE.parent.mkdir(parents=True, exist_ok=True)
    tmp = STATE.with_name(STATE.name + ".tmp")
    tmp.write_text(json.dumps(state, ensure_ascii=False, indent=1), encoding="utf-8", newline="\n")
    for attempt in range(3):   # 백신 등이 그 순간 파일을 쥐고 있으면 잠깐 뒤 다시
        try:
            os.replace(tmp, STATE)
            return
        except PermissionError:
            if attempt == 2:
                raise
            time.sleep(0.5)


def todays_runs(today):
    """오늘(한국 시각) 만든 Actions '아침 브리핑' 실행 [{status, conclusion, event, id, gen, failedStep}].
    gen: '브리핑 만들기' 단계의 결과(success·failure·cancelled 면 API 를 불렀다), failedStep: 실패한 단계 이름.
    워크플로가 아직 없거나 gh 가 실패하면 None."""
    code, out, _ = gh("run", "list", "--workflow", BRIEFING_WORKFLOW, "-R", REPO, "--limit", "10",
                      "--json", "databaseId,createdAt,status,conclusion,event")
    if code != 0:
        return None
    try:
        rows = json.loads(out or "[]")
    except ValueError:
        return None
    runs = []
    for x in rows:
        try:
            made = dt.datetime.fromisoformat(x["createdAt"].replace("Z", "+00:00")).astimezone(KST)
        except (KeyError, ValueError):
            continue
        if made.date().isoformat() != today:
            continue
        r = {"id": x.get("databaseId"), "status": x.get("status"), "conclusion": x.get("conclusion"),
             "event": x.get("event"), "gen": None, "failedStep": None}
        if r["status"] == "completed":
            c, o, _ = gh("run", "view", str(r["id"]), "-R", REPO, "--json", "jobs")
            try:
                steps = [st for j in json.loads(o).get("jobs") or [] for st in j.get("steps") or []] if c == 0 else []
            except ValueError:
                steps = []
            for st in steps:
                if st.get("name") == GEN_STEP:
                    r["gen"] = st.get("conclusion")
                if st.get("conclusion") == "failure" and r["failedStep"] is None:
                    r["failedStep"] = st.get("name")
        runs.append(r)
    return runs


def orca_md(date):
    """보관함의 그날 Orca 브리핑(우리가 쓴 사본이 아닌 것) 또는 None."""
    main = BRIEFING_DIR / f"{date}.md"
    if main.exists() and MARKER_PREFIX not in main.read_text(encoding="utf-8"):
        return main
    return None


def vault_copy_path(date):
    """보관함 사본을 쓸 곳. 같은 날 Orca 브리핑 파일이 있으면 덮지 않고 -api 를 붙인다."""
    return BRIEFING_DIR / (f"{date}-api.md" if orca_md(date) else f"{date}.md")


def is_api_version(briefing):
    """briefing_api.py 가 만든 판인지. 그 판의 sourceHash 는 sourceHash 를 뺀 JSON 의 sha256 앞 12자다(briefing_api.review 와
    같은 계산). publish_briefing.py(보관함 md 에서 만든 판)는 md 파일의 해시를 적으므로 맞지 않는다."""
    if not isinstance(briefing, dict) or not isinstance(briefing.get("sourceHash"), str):
        return False
    body = {k: v for k, v in briefing.items() if k != "sourceHash"}
    digest = hashlib.sha256(json.dumps(body, ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:12]
    return digest == briefing["sourceHash"]


def save_vault_copy(briefing):
    date = briefing.get("date")
    if not date:
        return "올라간 브리핑에 날짜가 없어 사본을 남기지 않음"
    if not is_api_version(briefing):
        # 보관함 md 에서 만든 판(publish_briefing): 원본이 보관함에 있다. md 가 그 뒤 고쳐졌어도 API 판으로 잘못 쓰지 않는다
        return f"{date} 올라가 있음, 보관함 md 에서 만든 판이라 사본 안 씀"
    if not BRIEFING_DIR.exists():
        return f"보관함 폴더가 없어 사본을 남기지 않음({BRIEFING_DIR})"
    text = render(briefing)
    path = vault_copy_path(date)
    if path.exists() and path.read_text(encoding="utf-8") == text:
        return f"{date} 올라가 있음, 보관함 사본 {path.name} 그대로"
    path.write_text(text, encoding="utf-8", newline="\n")
    return f"{date} 올라가 있음, 보관함 사본 {path.name} 씀"


def _date_of(text):
    try:
        d = json.loads(text)
    except (TypeError, ValueError):
        return None
    return d.get("date") if isinstance(d, dict) else None


def put_latest(date, text):
    """latest.json 을 date 판으로(지난 날짜로 되돌리지 않는다. briefing_api.publish·publish_briefing 과 같은 규칙).
    → 바꿨으면 True. 네트워크·로그인 오류는 RuntimeError."""
    _, old = current("briefing/latest.json")
    old_date = _date_of(old) if old else None
    if old_date and old_date > date:
        return False
    return put("briefing/latest.json", text, f"data: 최신 브리핑 {date}")


def fix_latest(date, text):
    """오늘 것은 올라갔는데 latest.json 이 그보다 옛 날짜면(올리다 latest 만 실패) 오늘 것으로 맞춘다. → 기록할 말 또는 ''."""
    try:
        _, old = current("briefing/latest.json")
        old_date = _date_of(old) if old else None
        if old_date and old_date >= date:
            return ""
        put("briefing/latest.json", text, f"data: 최신 브리핑 {date}")
        return f"latest.json 이 {old_date or '없음'} 이라 {date} 로 맞춤"
    except (OSError, RuntimeError) as e:
        return f"latest.json 을 확인하지 못함(다음 시간에 다시): {str(e)[:150]}"


def republish_saved(today):
    """검사를 통과했는데 올리지 못한 오늘 이 PC 판(briefing-runs/briefing-날짜.json, briefing_api 의 --out-dir 결과)을
    API 없이 다시 올린다. → None(다시 올릴 것이 없음) 또는 (올렸는지, 기록할 한 줄).
    올리기 전에 날짜, briefing_api 가 만든 판인지(내용 해시), 개인 맥락 낱말을 다시 본다. 원문 겹침 검사는 briefing_api 가 마쳤다."""
    path = RUNS_DIR / f"briefing-{today}.json"
    if not path.exists():
        return None
    try:
        b = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        return False, f"이 PC 결과 {path.name} 를 읽지 못해 다시 올리지 않음({type(e).__name__})"
    if not isinstance(b, dict) or b.get("date") != today or not is_api_version(b):
        return False, f"이 PC 결과 {path.name} 가 오늘 briefing_api 판이 아니라(날짜·해시) 다시 올리지 않음"
    hits = private_hits(b)
    if hits:
        return False, f"이 PC 결과 {path.name} 에 개인 맥락({hits[0][1]})이 있어 다시 올리지 않음"
    text = json.dumps(b, ensure_ascii=False, indent=1)   # briefing_api.to_text 와 같은 모양
    try:
        put(f"briefing/{today}.json", text, f"data: {today} 브리핑")
        put_latest(today, text)
    except (OSError, RuntimeError) as e:
        return False, f"이 PC 결과 {path.name} 를 다시 올리지 못함: {str(e)[:200]}"
    return True, f"{today} 것이 없어 검사를 통과한 이 PC 결과 {path.name} 를 API 없이 다시 올림"


def publish_vault_md(today, reason, state, deadline=None):
    """받침: 보관함의 그날 Orca 브리핑을 publish_briefing 으로 올린다(개인 맥락 검사를 거침).
    남은 시간이 1분 안쪽이면 다음 시간으로 미룬다(다음 시간에 같은 받침이 돈다)."""
    md = orca_md(today)
    if md is None:
        return f"{reason}; 보관함에 오늘 Orca 브리핑이 없어 대신 올릴 것도 없음"
    digest = hashlib.sha256(md.read_bytes()).hexdigest()[:12]
    day = state.setdefault(today, {})
    if day.get("vaultFailed") == digest:
        return f"{reason}; 보관함 브리핑 {md.name} 은 앞서 올리지 못했고 그 뒤 바뀌지 않아 다시 하지 않음"
    left = left_seconds(deadline) if deadline else 300
    if left < 60:
        return f"{reason}; 남은 시간이 모자라 보관함 브리핑 {md.name} 은 다음 시간에 대신 올림"
    code, out = run([PY, "-X", "utf8", str(HERE / "publish_briefing.py"), "--file", str(md)], timeout=min(300, left))
    last = summary_line([x.strip() for x in out.splitlines() if x.strip()]) or str(code)
    if code != 0:
        if code == VAULT_REFUSED:  # 내용 때문(개인 맥락 등): 파일이 바뀌기 전에는 다시 해도 같다
            day["vaultFailed"] = digest
            save_state(state, today)
        return f"{reason}; 보관함 브리핑 {md.name} 을 대신 올리지 못함(종료 코드 {code}): {out[-300:]}"
    return f"{reason}; 보관함 브리핑 {md.name} 을 대신 올림({last})"


def cleanup_runs(today):
    """30일 넘은 이 PC 실행 기록을 지운다(X 원문이 들어 있어 오래 두지 않는다)."""
    if not RUNS_DIR.exists():
        return
    cutoff = dt.datetime.now().timestamp() - RUNS_KEEP_DAYS * 86400
    for f in RUNS_DIR.iterdir():
        try:
            if f.is_file() and f.stat().st_mtime < cutoff:
                f.unlink()
        except OSError:
            pass


def local_briefing(today, attempt, timeout):
    """이 PC 에서 briefing_api.py 를 돌려 공개까지 한다(X 입력은 briefing_api.py 가 오늘 것이면 저절로 씀).
    → (종료 코드, 기록할 한 줄). 전체 출력은 RUNS_DIR 의 run-날짜-차례.log 에만 남긴다."""
    if not BRIEFING_PY.exists():
        return NO_API, f"브리핑 전용 파이썬이 없음({BRIEFING_PY}, tools/requirements-briefing.txt 로 만든다)"
    RUNS_DIR.mkdir(parents=True, exist_ok=True)
    cleanup_runs(today)
    stem = f"run-{today}-{attempt}"
    code, out = run([str(BRIEFING_PY), "-X", "utf8", str(HERE / "briefing_api.py"), "--date", today,
                     "--save-response", str(RUNS_DIR / f"{stem}.json"), "--out-dir", str(RUNS_DIR)], timeout=timeout)
    try:
        (RUNS_DIR / f"{stem}.log").write_text(out + "\n", encoding="utf-8", newline="\n")
    except OSError:
        pass
    rows = [x.strip() for x in out.splitlines() if x.strip()]
    cost = next((x for x in reversed(rows) if x.startswith("비용:")), "")
    fail = next((x for x in rows if x.startswith("실패(올리지 않음)")), "")
    end = fail or summary_line(rows)
    return code, " · ".join(x[:300] for x in (end, cost) if x) or "출력 없음"


def briefing_step(now, deadline):
    today = now.date().isoformat()
    try:
        _, text = current(f"briefing/{today}.json")   # gh api 로 gh-pages 를 바로 본다(Pages 캐시를 거치지 않음)
    except RuntimeError as e:  # 네트워크·로그인 문제: '없음'으로 치면 쓸데없이 실행하게 된다
        return f"{today} 것을 확인하지 못해 이번에는 건너뜀: {str(e)[:200]}"
    if text:
        try:
            briefing = json.loads(text)
        except ValueError:
            return f"{today} 브리핑 JSON 을 읽지 못함"
        line = save_vault_copy(briefing)
        fixed = fix_latest(today, text)
        return line + (f"; {fixed}" if fixed else "")
    if now.time() < MORNING_AT:
        return f"{today} 것은 아직 없음({MORNING_AT:%H:%M} 뒤에 이 PC 가 만듦)"

    state = load_state()
    day = state.setdefault(today, {})
    # 0) 이 PC 가 만들어 검사를 통과했는데 올리지 못한 판이 있으면 API 없이 다시 올린다. 안 되면 아래 받침으로 간다
    again = republish_saved(today)
    if again and again[0]:
        return again[1]
    note = f" ({again[1]})" if again else ""
    runs = todays_runs(today) or []
    if any(r["status"] != "completed" for r in runs):
        return f"{today} 것이 없음, Actions '아침 브리핑'이 돌고 있어 기다림{note}"
    local = day.setdefault("local", [])
    spent = [f"Actions {r['id']}" for r in runs if r["gen"] in ("success", "failure", "cancelled")]
    spent += [f"이 PC {str(r.get('at', ''))[11:16]}" for r in local if r.get("spent", True)]
    if again and not spent:   # 오늘 결과 파일이 있으면 기록이 없어도 API 를 쓴 날이다
        spent.append(f"이 PC 결과 briefing-{today}.json")
    if spent:  # 같은 날 다시 만들면 비용이 다시 든다(하루 API 실행 상한). 받침만 한다
        return publish_vault_md(today, f"{today} 것이 없음, 오늘 실행({', '.join(spent)})이 이미 API 를 쓰고 끝나 "
                                       f"다시 만들지 않음{note}", state, deadline)

    # 1) 이 PC 에서 만들어 올린다(X 입력 포함)
    if len(local) < MAX_LOCAL_PER_DAY:
        left = left_seconds(deadline)
        if left < LOCAL_MIN_LEFT.total_seconds():
            return f"{today} 것이 없음, 이번 시간은 남은 시간이 모자라 다음 시간에 이 PC 에서 만듦"
        rec = {"at": now.isoformat(timespec="minutes"), "code": None, "spent": True}   # 도중에 끊기면 쓴 것으로 친다
        local.append(rec)
        save_state(state, today)
        code, summary = local_briefing(today, len(local), timeout=min(LOCAL_TIMEOUT, left - 120))
        rec.update(code=code, spent=code != NO_API)
        save_state(state, today)
        msg = f"이 PC 에서 만들기({len(local)}/{MAX_LOCAL_PER_DAY}) 종료 코드 {code}: {summary}"
        if code == 0:
            return msg   # 보관함 사본은 다음 시간에 남긴다(09:00 Orca 실행과 같은 파일을 다투지 않게)
        if code == UPLOAD_FAILED:   # 방금 GitHub 쪽이 실패했으니 받침(같은 GitHub)으로 덮지 않고 다음 시간에 이 판을 다시 올린다
            return msg + "; 검사를 통과한 결과는 다음 시간에 API 없이 다시 올림"
        if rec["spent"]:
            return publish_vault_md(today, msg + "; API 를 쓰고 실패해 같은 날 다시 만들지 않음", state, deadline)
        reason = msg + "; API 를 쓰기 전에 실패"
    else:
        reason = f"{today} 것이 없음, 이 PC 에서 {len(local)}번 다 API 를 쓰기 전에 실패"

    # 2) 받침: 보관함의 그날 Orca 브리핑
    if orca_md(today):
        return publish_vault_md(today, reason, state, deadline)
    if now.time() < DISPATCH_AFTER:
        return f"{reason}; 보관함 Orca 브리핑(09:00)을 기다림"

    # 3) 마지막 받침: Actions '아침 브리핑'을 직접 실행(이 PC 경로가 API 를 쓰기 전에 실패했고 Orca 브리핑도 없을 때만)
    if any(r["failedStep"] == SECRET_STEP for r in runs):
        reason += "; 오늘 Actions 실행은 비밀값 ANTHROPIC_API_KEY 가 없어 실패함"
    count = day.get("dispatched", 0)
    if count >= MAX_DISPATCH_PER_DAY:
        return f"{reason}; 오늘 이미 Actions 를 {count}번 직접 실행함(Actions '아침 브리핑' 기록 확인)"
    last = day.get("lastAt")
    if last and now - dt.datetime.fromisoformat(last) < DISPATCH_GAP:
        return f"{reason}; {last[11:16]}에 직접 실행한 Actions 를 기다림"
    code, out = run(["gh", "workflow", "run", BRIEFING_WORKFLOW, "-R", REPO], timeout=120)
    if code != 0:
        return f"{reason}; Actions 직접 실행도 실패({out[:160]}), 보관함 Orca 브리핑도 없음"
    day.update(dispatched=count + 1, lastAt=now.isoformat(timespec="minutes"))
    save_state(state, today)
    return f"{reason}; 보관함 Orca 브리핑이 없어 Actions '아침 브리핑'을 직접 실행함({count + 1}/{MAX_DISPATCH_PER_DAY})"


# ---------------------------------------------------------------- 같은 소식 잇기(그림자)


def shadow_step(deadline):
    """tools/links_shadow.py 를 한 번 돌린다 → 기록할 한 줄(출력 마지막 줄. 제목·주소·열쇠는 찍지 않는다)."""
    if left_seconds(deadline) < SHADOW_MIN_LEFT:
        return "이번 시간은 남은 시간이 모자라 건너뜀"
    code, out = run([PY, "-X", "utf8", "-B", str(HERE / "links_shadow.py")], timeout=SHADOW_TIMEOUT)
    last = summary_line([x.strip() for x in out.splitlines() if x.strip()])
    return last[:400] if code == 0 else f"종료 코드 {code}: {last[:300] or '출력 없음'}"


# ---------------------------------------------------------------- 진입점


def main():
    now = dt.datetime.now(KST)
    deadline = now + TICK_BUDGET
    print(f"[{now:%Y-%m-%d %H:%M}]")
    lock = take_lock()   # 끝날 때까지 쥐고 있는다(프로세스가 끊겨도 끝나면 풀린다)
    if lock is None:
        print(" 다른 실행이 돌고 있어(또는 잠금 파일을 열지 못해) 이번 시간은 건너뜀")
        return 0
    with lock:
        return steps(now, deadline)


def steps(now, deadline):
    try:
        line = x_step(now)
        if line:
            print(" X 수집:", line)
    except StateError as e:
        print(" X 수집 건너뜀:", e)
    except Exception as e:  # 한 단계가 실패해도 다음 단계는 돈다
        print(" X 수집 실패:", type(e).__name__)

    try:   # X 수집 바로 뒤, 그리고 매 실행: 아직 안 올린 새 앱용 X 피드가 있으면 봉인해 올린다
        line = x_feed_step()
        if line:
            print(" X 피드:", line)
    except Exception as e:
        print(" X 피드 실패:", type(e).__name__)

    try:
        print(" 브리핑:", briefing_step(dt.datetime.now(KST), deadline))
    except Exception as e:
        print(" 브리핑 확인 실패:", str(e)[:200])

    try:
        age = feed_age_hours()
        if age > STALE_HOURS:
            code, out = run(["gh", "workflow", "run", "collect.yml", "-R", REPO], timeout=120)
            print(f" 수집: {age:.1f}시간 묵어서 직접 실행 ({'ok' if code == 0 else out[:200]})")
        else:
            print(f" 수집: {age:.1f}시간 전 것이라 그대로 둠")
    except Exception as e:
        print(" 수집 확인 실패:", str(e)[:200])

    try:   # 같은 소식 잇기 그림자 운행: 따로 띄운 파이썬이라 멈추거나 죽어도 이 실행은 상한 뒤 다음 단계로 간다
        print(" 같은 소식(그림자):", shadow_step(deadline))
    except Exception as e:
        print(" 같은 소식(그림자) 실패:", type(e).__name__)

    left = left_seconds(deadline)
    if left < 120:
        print(" 설명: 이번 시간은 남은 시간이 모자라 다음 시간에 만듦")
        return 0
    code, out = run([PY, "-X", "utf8", str(HERE / "explain.py")], timeout=min(3000, left))
    print(" 설명:", " / ".join(out.splitlines()[-2:]) if out else code)
    return 0


if __name__ == "__main__":
    sys.exit(main())
