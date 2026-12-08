"""X 피드 봉인 시험 벡터(tools/tests/fixtures/x-feed-seal-vector.json)를 만든다. 파이썬 쪽(tools/seal_x_feed.py)과 앱 쪽 풀기
코드가 같은 파일로 형식 계약을 확인한다.

    "%LOCALAPPDATA%\\trend-radar\\briefing-venv\\Scripts\\python.exe" -X utf8 tools/tests/make_seal_vector.py

열쇠·nonce 는 시험용 고정값이다(진짜 열쇠 아님, 실제 봉인은 nonce 를 매번 무작위로 뽑는다). 평문은 지어낸 작은 XFeed 견본이다.
모양: {"keyB64", "aad", "plaintext", "sealed": {"v", "alg", "data"}} — data 는 nonce 12바이트 || 암호문 || 태그 16바이트의
표준 base64(CryptoKit AES.GCM.SealedBox(combined:) 와 같은 배치).
"""

import base64
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import seal_x_feed as sx  # noqa: E402

VECTOR = HERE / "fixtures" / "x-feed-seal-vector.json"
TEST_KEY = bytes(range(32))                 # 시험용 고정 열쇠(진짜 열쇠 아님)
TEST_NONCE = bytes(range(0xA0, 0xAC))       # 시험용 고정 nonce(실제 봉인은 매번 os.urandom(12))
SAMPLE_FEED = {                             # 지어낸 견본(앱 XFeed 모양). 실제 글이 아니다
    "generatedAt": "2026-12-08T08:30:00+09:00",
    "window": {"hours": 24, "from": "2026-12-07T08:30:00+09:00", "to": "2026-12-08T08:30:00+09:00"},
    "count": 1,
    "items": [{"id": "1", "url": "https://x.com/example/status/1", "authorName": "견본 계정", "handle": "example",
               "createdAt": "2026-12-07T23:00:00Z", "summary": "시험용 견본 요약이에요(실제 글 아님).",
               "likes": 12, "reposts": 3, "links": ["https://example.com/"]}],
}


def build():
    key_b64 = base64.b64encode(TEST_KEY).decode("ascii")
    plaintext = json.dumps(SAMPLE_FEED, ensure_ascii=False, separators=(",", ":"))
    sealed = sx.seal(plaintext.encode("utf-8"), key_b64, nonce=TEST_NONCE)
    return {"keyB64": key_b64, "aad": sx.AAD.decode("ascii"), "plaintext": plaintext, "sealed": sealed}


def main():
    VECTOR.parent.mkdir(parents=True, exist_ok=True)
    VECTOR.write_text(json.dumps(build(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(f"시험 벡터 씀: {VECTOR}")


if __name__ == "__main__":
    main()
