"""GitHub Pages 브랜치(gh-pages)에 파일 하나를 올리는 공용 함수. gh CLI 로그인(이 PC 키링)을 쓴다."""

import base64
import json
import subprocess
import sys

REPO = "didgmltmd/trend-radar"
BRANCH = "gh-pages"
TIMEOUT = 60  # 네트워크가 반쯤 끊겨 gh 가 멈춰도 매시간 작업 전체가 묶이지 않게


def gh(*args, input_=None, timeout=TIMEOUT):
    """(종료 코드, stdout, stderr). 시간 초과는 124, gh 를 못 찾으면 127."""
    try:
        r = subprocess.run(["gh", *args], input=input_, capture_output=True, text=True, encoding="utf-8",
                           timeout=timeout)
    except subprocess.TimeoutExpired:
        return 124, "", f"gh {args[0] if args else ''} 시간 초과({timeout}초)"
    except OSError as e:
        return 127, "", f"gh 를 실행하지 못함: {e}"
    return r.returncode, r.stdout, r.stderr


def current(path):
    """(sha, 글) 또는 파일이 없으면 (None, None). 네트워크·로그인 오류는 '없음'으로 치지 않고 RuntimeError.

    Contents API 는 1MB 가 넘는 파일의 content 를 빈 글로 준다(encoding "none"). 그 빈 글을 그대로 돌려주면
    부르는 쪽(explain.py)이 '처음'으로 알고 빈 저장소로 덮어써 기존 내용을 지운다. 그래서 크기가 있는데 content 가
    비었으면 raw 로 한 번 더 읽고, 바이트 길이가 size 와 같을 때만 돌려준다. 아니면 RuntimeError(덮어쓰지 않는다).
    """
    code, out, err = gh("api", f"repos/{REPO}/contents/{path}?ref={BRANCH}")
    if code != 0:
        if "HTTP 404" in err or '"status":"404"' in out:
            return None, None
        raise RuntimeError(f"{path} 확인 실패: {(err or out).strip()[:300]}")
    d = json.loads(out)
    if not isinstance(d, dict) or "sha" not in d:
        raise RuntimeError(f"{path} 확인 실패: 파일이 아닌 응답")
    size = int(d.get("size") or 0)
    content = d.get("content") or ""
    if d.get("encoding") == "base64" and (content or size == 0):
        return d["sha"], base64.b64decode(content).decode("utf-8")
    data = raw_bytes(path)
    if data is None or len(data) != size:
        got = "실패" if data is None else f"{len(data)}바이트"
        raise RuntimeError(f"{path} 가 커서({size}바이트) 내용을 읽지 못함(raw {got}) — 덮어쓰지 않는다")
    return d["sha"], data.decode("utf-8")


def raw_bytes(path):
    """gh-pages 의 파일 본문을 raw 로(1MB 넘는 파일용). 실패하면 None."""
    try:
        r = subprocess.run(["gh", "api", "-H", "Accept: application/vnd.github.raw+json",
                            f"repos/{REPO}/contents/{path}?ref={BRANCH}"], capture_output=True, timeout=TIMEOUT)
    except (subprocess.TimeoutExpired, OSError):
        return None
    return r.stdout if r.returncode == 0 else None


WARN_BYTES = 900_000      # 이보다 크면 경고(부르는 쪽이 줄일 때가 됐다는 뜻)
HARD_BYTES = 5_000_000    # 이보다 크면 올리지 않는다(앱이 받기에도 너무 큼)


def put(path, text, message):
    n = len(text.encode("utf-8"))
    if n > HARD_BYTES:
        raise RuntimeError(f"{path} 가 너무 큼({n}바이트 > {HARD_BYTES}) — 올리지 않는다")
    if n > WARN_BYTES:
        print(f"경고: {path} {n}바이트(> {WARN_BYTES})", file=sys.stderr)
    sha, old = current(path)
    if old == text:
        return False
    body = {"message": message, "branch": BRANCH, "content": base64.b64encode(text.encode("utf-8")).decode()}
    if sha:
        body["sha"] = sha
    code, _, err = gh("api", "-X", "PUT", f"repos/{REPO}/contents/{path}", "--input", "-", input_=json.dumps(body))
    if code != 0:
        raise RuntimeError(f"{path} 올리기 실패: {err.strip()[:300]}")
    return True
