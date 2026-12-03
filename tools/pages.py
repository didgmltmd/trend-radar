"""GitHub Pages 브랜치(gh-pages)에 파일 하나를 올리는 공용 함수. gh CLI 로그인(이 PC 키링)을 쓴다."""

import base64
import json
import subprocess

REPO = "didgmltmd/trend-radar"
BRANCH = "gh-pages"


def gh(*args, input_=None):
    r = subprocess.run(["gh", *args], input=input_, capture_output=True, text=True, encoding="utf-8")
    return r.returncode, r.stdout, r.stderr


def current(path):
    code, out, _ = gh("api", f"repos/{REPO}/contents/{path}?ref={BRANCH}")
    if code != 0:
        return None, None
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
