"""App Store Connect 첫 준비: 저장소 비밀값 네 개를 넣고, 앱·위젯 번들 ID를 등록한다.

    python tools/asc_setup.py --key D:\\orca\\keys\\AuthKey_XXXX.p8 --key-id XXXX --issuer <Issuer ID> --team <팀 ID>

- p8 파일 내용은 화면에 찍지 않고 gh에 표준 입력으로만 넘긴다.
- 번들 ID는 이미 있으면 건너뛴다. 앱 레코드(App Store Connect의 '새로운 앱')는 Apple API로 만들 수 없어 주인이 웹에서 만든다.
- 필요한 것: pip install pyjwt cryptography
"""

import argparse
import json
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO = "didgmltmd/trend-radar"
BUNDLES = [
    ("com.didgmltmd.trendradar", "Trend Radar"),
    ("com.didgmltmd.trendradar.widget", "Trend Radar Widget"),
]


def token(key_path, key_id, issuer):
    import jwt  # pyjwt

    now = int(time.time())
    return jwt.encode({"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      Path(key_path).read_text(), algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})


def asc(method, path, tok, body=None):
    req = urllib.request.Request(f"https://api.appstoreconnect.apple.com{path}", method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


def set_secret(name, value):
    r = subprocess.run(["gh", "secret", "set", name, "-R", REPO], input=value, text=True, capture_output=True)
    if r.returncode != 0:
        raise RuntimeError(f"{name} 등록 실패: {r.stderr.strip()}")
    print(f"비밀값 {name} 등록함")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--key", required=True)
    ap.add_argument("--key-id", required=True)
    ap.add_argument("--issuer", required=True)
    ap.add_argument("--team", required=True)
    a = ap.parse_args()

    tok = token(a.key, a.key_id, a.issuer)
    code, body = asc("GET", "/v1/bundleIds?limit=200&fields[bundleIds]=identifier", tok)
    if code != 200:
        print(f"키 확인 실패({code}): {json.dumps(body.get('errors', body), ensure_ascii=False)[:400]}")
        return 1
    print("API 키가 App Store Connect에 붙는 것 확인")
    have = {b["attributes"]["identifier"] for b in body.get("data", [])}
    for ident, name in BUNDLES:
        if ident in have:
            print(f"번들 ID {ident} 이미 있음")
            continue
        code, body = asc("POST", "/v1/bundleIds", tok, {"data": {"type": "bundleIds", "attributes": {
            "identifier": ident, "name": name, "platform": "IOS"}}})
        print(f"번들 ID {ident} {'등록함' if code == 201 else f'등록 실패({code}) ' + str(body.get('errors'))[:300]}")

    set_secret("APPLE_TEAM_ID", a.team)
    set_secret("ASC_KEY_ID", a.key_id)
    set_secret("ASC_ISSUER_ID", a.issuer)
    set_secret("ASC_KEY_P8", Path(a.key).read_text())
    return 0


if __name__ == "__main__":
    sys.exit(main())
