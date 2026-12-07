"""GitHub Pages 브랜치(gh-pages)에 파일 하나를 올리는 공용 함수. gh CLI 로그인(이 PC 키링)을 쓴다."""

import base64
import json
import subprocess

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
    """(sha, 글) 또는 파일이 없으면 (None, None). 네트워크·로그인 오류는 '없음'으로 치지 않고 RuntimeError."""
    code, out, err = gh("api", f"repos/{REPO}/contents/{path}?ref={BRANCH}")
    if code != 0:
        if "HTTP 404" in err or '"status":"404"' in out:
            return None, None
        raise RuntimeError(f"{path} 확인 실패: {(err or out).strip()[:300]}")
    d = json.loads(out)
    return d["sha"], base64.b64decode(d["content"]).decode("utf-8")


def put(path, text, message):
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
