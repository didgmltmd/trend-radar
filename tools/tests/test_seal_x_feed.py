"""tools/seal_x_feed.py 시험(네트워크·gh 없이, 지어낸 견본과 시험용 열쇠만). gh-pages 올리기(put)는 가짜로 바꾼다.

봉인·풀기 시험은 cryptography 가 있어야 돈다(브리핑 전용 가상 환경). 시스템 파이썬에서는 건너뛰고, 올릴지 가르는 부분
(pending·upload_reason, 표준 라이브러리만)은 어디서나 돈다. 모두 돌리려면:

    "%LOCALAPPDATA%\\trend-radar\\briefing-venv\\Scripts\\python.exe" -X utf8 -m unittest discover -s tools/tests -v
"""

import base64
import contextlib
import hashlib
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

TOOLS = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOLS))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import seal_x_feed as sx  # noqa: E402

try:
    import cryptography  # noqa: F401
    HAVE_CRYPTO = True
except ImportError:
    HAVE_CRYPTO = False
need_crypto = unittest.skipUnless(HAVE_CRYPTO, "cryptography 없음(브리핑 전용 가상 환경 파이썬으로 돌린다)")

VECTOR = Path(__file__).resolve().parent / "fixtures" / "x-feed-seal-vector.json"
KEY_A = base64.b64encode(bytes(range(32))).decode()            # 시험용 열쇠(진짜 열쇠 아님)
KEY_B = base64.b64encode(bytes(range(100, 132))).decode()
SUMMARY = "지어낸 견본 요약 문장이에요"


def feed_bytes(summary=SUMMARY, **extra):
    doc = {"generatedAt": "2026-12-08T08:30:00+09:00", "window": {"hours": 24}, "count": 1,
           "items": [{"id": "1", "url": "https://x.com/example/status/1", "authorName": "견본", "handle": "example",
                      "createdAt": "2026-12-07T23:00:00Z", "summary": summary, "likes": 1, "reposts": 0,
                      "links": ["https://example.com/"]}]}
    doc.update(extra)
    return json.dumps(doc, ensure_ascii=False, indent=1).encode("utf-8")


def flip(data_b64, index):
    raw = bytearray(base64.b64decode(data_b64))
    raw[index] ^= 0x01
    return base64.b64encode(bytes(raw)).decode()


class KeyTest(unittest.TestCase):
    def test_key_must_be_32_bytes(self):
        for n in (16, 31, 33, 64):
            with self.assertRaises(sx.SealError) as c:
                sx.parse_key(base64.b64encode(bytes(n)).decode())
            self.assertEqual(c.exception.code, sx.EXIT_KEY)
            self.assertIn(f"{n}바이트", str(c.exception))

    def test_key_must_be_standard_base64(self):
        good = KEY_A
        for bad in ("", "   ", "not base64!!", good.rstrip("="), good.replace("A", "-", 1), good[:20] + "\n" + good[20:]):
            with self.assertRaises(sx.SealError) as c:
                sx.parse_key(bad)
            self.assertEqual(c.exception.code, sx.EXIT_KEY)
            if bad.strip():
                self.assertNotIn(bad.strip(), str(c.exception))   # 열쇠 값을 문구에 넣지 않는다

    def test_key_outer_whitespace_trimmed(self):
        self.assertEqual(sx.parse_key(f"  {KEY_A}\r\n"), bytes(range(32)))

    def test_key_from_env_then_dotenv(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp, True)
        env_file = tmp / ".env"
        env_file.write_text(f"OTHER=1\nX_FEED_KEY=\"{KEY_B}\"\n", encoding="utf-8")
        with mock.patch.dict(os.environ, {"X_FEED_KEY": KEY_A}):
            self.assertEqual(sx.load_key(env_file), KEY_A)          # 환경 변수가 먼저
        with mock.patch.dict(os.environ, {"X_FEED_KEY": "  "}):
            self.assertEqual(sx.load_key(env_file), KEY_B)          # 비어 있으면 .env
        with mock.patch.dict(os.environ, {"X_FEED_KEY": "", "GITHUB_ACTIONS": "true"}):
            with self.assertRaises(sx.SealError) as c:             # 공개 Actions 에서는 .env 를 읽지 않는다
                sx.load_key(env_file)
            self.assertEqual(c.exception.code, sx.EXIT_KEY)
        with mock.patch.dict(os.environ, {"X_FEED_KEY": ""}), self.assertRaises(sx.SealError):
            sx.load_key(tmp / "없는.env")


class FeedCheckTest(unittest.TestCase):
    def test_valid_feed(self):
        self.assertEqual(sx.check_feed(feed_bytes()), (1, "2026-12-08T08:30:00+09:00"))
        self.assertEqual(sx.check_feed(feed_bytes(items=[]))[0], 0)

    def test_rejects_non_feed(self):
        cases = [b"\xff\xfe", b"{not json", b"[]", json.dumps({"count": 0}).encode(),
                 json.dumps({"items": {"id": "1"}}).encode(), json.dumps({"items": [{"url": "u"}]}).encode(),
                 json.dumps({"items": [], "visibility": "local-only"}).encode(),       # 브리핑 입력
                 json.dumps({"items": [], "posts": []}).encode(),                       # 하루 파일
                 json.dumps({"items": [{"id": "1", "text": "원문"}]}).encode()]         # 원문 칸
        for raw in cases:
            with self.assertRaises(sx.SealError, msg=raw[:40]) as c:
                sx.check_feed(raw)
            self.assertEqual(c.exception.code, sx.EXIT_INPUT)
        # 이 PC 전용 파일(브리핑 입력·하루 파일 모양)은 items 가 없어도 그 까닭을 분명히 말한다
        for doc in ({"visibility": "local-only", "posts": [{"id": "1", "text": "원문"}]}, {"listId": "1", "posts": []},
                    {"generatedAt": "x", "listId": "123", "items": [{"id": "1"}]},
                    {"items": [{"id": "1", "listId": "123", "note": "n"}], "top": [{"id": "1", "text": "원문"}]}):
            with self.assertRaises(sx.SealError) as c:
                sx.check_feed(json.dumps(doc).encode())
            self.assertIn("이 PC 전용", str(c.exception))

    def test_allowlist_not_blocklist(self):
        """허용 목록: 앱용 피드 칸(맨 위·window·항목) 밖의 칸이 하나라도 있으면 막는다(이름을 모르는 원문 칸도)."""
        def without(key):
            doc = json.loads(feed_bytes())
            doc.pop(key)
            return json.dumps(doc).encode()

        def item_with(**extra):
            doc = json.loads(feed_bytes())
            doc["items"][0].update(extra)
            return json.dumps(doc, ensure_ascii=False).encode()

        cases = [feed_bytes(listId="123"), feed_bytes(note="n"), feed_bytes(top=[{"id": "1", "text": "원문 비밀"}]),
                 feed_bytes(extra="x"), without("count"), without("window"), without("generatedAt"),
                 feed_bytes(window={"hours": 24, "listId": "123"}), feed_bytes(window="24h"),
                 item_with(rawText="원문 비밀"), item_with(listId="123"), item_with(note="n"), item_with(text="원문 비밀"),
                 item_with(score=1), json.dumps({"items": [{"id": "1", "rawText": "원문 비밀"}]}).encode()]
        for raw in cases:
            with self.assertRaises(sx.SealError, msg=raw[:80]) as c:
                sx.check_feed(raw)
            self.assertEqual(c.exception.code, sx.EXIT_INPUT)
            self.assertNotIn("원문 비밀", str(c.exception))   # 문구에 값을 넣지 않는다(칸 이름만)
        # 칸을 덜 채운 항목·window 는 받는다(앱이 id 말고는 모두 선택 값으로 읽는다)
        self.assertEqual(sx.check_feed(feed_bytes(items=[{"id": "1"}], window={}))[0], 1)

    def test_allowlist_matches_collector(self):
        """허용 목록이 수집기(private/x_collect.py, 이 PC 에만 있음)가 x-serve 로 내보낼 때 거는 검사와 같은지 본다.
        수집기가 앱용 칸을 더하면 봉인 쪽 허용 목록도 함께 고쳐야 한다(안 고치면 봉인이 거절해 올리지 않는다)."""
        import ast
        src = TOOLS.parent / "private" / "x_collect.py"
        if not src.exists():
            self.skipTest("private/x_collect.py 없음(이 PC 에만 있다)")
        found = {}
        for node in ast.parse(src.read_text(encoding="utf-8")).body:
            if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
                value = node.value
                if isinstance(value, ast.Call) and getattr(value.func, "id", "") == "frozenset" and value.args:
                    value = value.args[0]
                try:
                    found[node.targets[0].id] = frozenset(ast.literal_eval(value))
                except (ValueError, TypeError, SyntaxError):
                    pass
        self.assertEqual(sx.FEED_TOP_KEYS, found["SERVE_FEED_KEYS"])
        self.assertEqual(sx.FEED_ITEM_KEYS, found["FEED_KEYS"])
        self.assertEqual(sx.LOCAL_ONLY_KEYS, found["SERVE_FORBIDDEN"])


@need_crypto
class SealTest(unittest.TestCase):
    def test_round_trip_and_shape(self):
        plain = feed_bytes()
        sealed = sx.seal(plain, KEY_A)
        self.assertEqual(list(sealed), ["v", "alg", "data"])          # 다른 칸(평문 정보) 없음
        self.assertEqual((sealed["v"], sealed["alg"]), (1, "A256GCM"))
        raw = base64.b64decode(sealed["data"], validate=True)
        self.assertEqual(len(raw), 12 + len(plain) + 16)
        self.assertEqual(sx.open_sealed(sealed, KEY_A), plain)
        self.assertEqual(sx.open_sealed(json.loads(sx.to_text(sealed)), KEY_A), plain)
        self.assertNotIn(SUMMARY.encode(), sx.to_text(sealed).encode())

    def test_nonce_differs_each_time(self):
        plain = feed_bytes()
        a, b = sx.seal(plain, KEY_A), sx.seal(plain, KEY_A)
        self.assertNotEqual(a["data"], b["data"])
        self.assertNotEqual(base64.b64decode(a["data"])[:12], base64.b64decode(b["data"])[:12])

    def test_tamper_fails(self):
        plain = feed_bytes()
        sealed = sx.seal(plain, KEY_A)
        n = len(base64.b64decode(sealed["data"]))
        for index, what in ((0, "nonce"), (11, "nonce"), (12, "암호문"), (n - 17, "암호문"), (n - 16, "태그"), (n - 1, "태그")):
            bad = dict(sealed, data=flip(sealed["data"], index))
            with self.assertRaises(sx.SealError, msg=what):
                sx.open_sealed(bad, KEY_A)

    def test_aad_change_fails(self):
        plain = feed_bytes()
        with mock.patch.object(sx, "AAD", b"trend-radar/x-feed/v2"):
            other = sx.seal(plain, KEY_A)
        with self.assertRaises(sx.SealError):
            sx.open_sealed(other, KEY_A)
        aad = bytearray(sx.AAD)
        aad[0] ^= 0x01   # AAD 한 바이트
        with mock.patch.object(sx, "AAD", bytes(aad)):
            other = sx.seal(plain, KEY_A)
        with self.assertRaises(sx.SealError):
            sx.open_sealed(other, KEY_A)

    def test_wrong_key_fails(self):
        sealed = sx.seal(feed_bytes(), KEY_A)
        with self.assertRaises(sx.SealError):
            sx.open_sealed(sealed, KEY_B)
        with self.assertRaises(sx.SealError) as c:
            sx.seal(feed_bytes(), base64.b64encode(bytes(16)).decode())
        self.assertEqual(c.exception.code, sx.EXIT_KEY)

    def test_contract_shape_is_strict(self):
        sealed = sx.seal(feed_bytes(), KEY_A)
        for bad in (dict(sealed, generatedAt="x"), dict(sealed, v=2), dict(sealed, v=True), dict(sealed, alg="A128GCM"),
                    {"v": 1, "alg": "A256GCM"}, dict(sealed, data="AAAA"), dict(sealed, data=sealed["data"].rstrip("="))):
            with self.assertRaises(sx.SealError, msg=str(bad)[:60]):
                sx.open_sealed(bad, KEY_A)

    def test_test_nonce_only_12_bytes(self):
        with self.assertRaises(ValueError):
            sx.seal(feed_bytes(), KEY_A, nonce=bytes(8))


@need_crypto
class VectorTest(unittest.TestCase):
    """앱 쪽과 함께 쓰는 시험 벡터(시험용 고정 열쇠·nonce)."""

    def setUp(self):
        self.v = json.loads(VECTOR.read_text(encoding="utf-8"))

    def test_vector_shape(self):
        self.assertEqual(sorted(self.v), ["aad", "keyB64", "plaintext", "sealed"])
        self.assertEqual(self.v["aad"], "trend-radar/x-feed/v1")
        self.assertEqual(self.v["aad"].encode("ascii"), sx.AAD)
        self.assertEqual(list(self.v["sealed"]), ["v", "alg", "data"])
        import make_seal_vector as mk
        self.assertEqual(base64.b64decode(self.v["keyB64"]), mk.TEST_KEY)   # 시험용 고정 열쇠(진짜 열쇠 아님)
        self.assertEqual(json.loads(self.v["plaintext"]), mk.SAMPLE_FEED)
        sx.check_feed(self.v["plaintext"].encode("utf-8"))

    def test_vector_opens(self):
        self.assertEqual(sx.open_sealed(self.v["sealed"], self.v["keyB64"]), self.v["plaintext"].encode("utf-8"))

    def test_vector_reproduced_with_its_nonce(self):
        nonce = base64.b64decode(self.v["sealed"]["data"])[:12]
        again = sx.seal(self.v["plaintext"].encode("utf-8"), self.v["keyB64"], nonce=nonce)
        self.assertEqual(again, self.v["sealed"])
        import make_seal_vector as mk
        self.assertEqual(mk.build(), self.v)    # 만드는 스크립트와 파일이 어긋나지 않는다

    def test_vector_tamper_fails(self):
        bad = dict(self.v["sealed"], data=flip(self.v["sealed"]["data"], 20))
        with self.assertRaises(sx.SealError):
            sx.open_sealed(bad, self.v["keyB64"])


class Files(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.src = self.tmp / "x-feed.json"
        self.state = self.tmp / "x-feed-sealed.json"
        self.env_file = self.tmp / ".env"          # 진짜 저장소 .env 를 읽지 않는다
        self.env_file.write_text(f"X_FEED_KEY={KEY_A}\n", encoding="utf-8")
        patcher = mock.patch.dict(os.environ, {"X_FEED_KEY": ""})
        patcher.start()
        self.addCleanup(patcher.stop)
        os.environ.pop("GITHUB_ACTIONS", None)
        env_patch = mock.patch.object(sx, "ENV_FILE", self.env_file)
        env_patch.start()
        self.addCleanup(env_patch.stop)
        self.puts = []
        self.put_error = None

        def fake_put(path, text, message):
            if self.put_error:
                raise self.put_error
            self.puts.append((path, text, message))
            return True
        put_patch = mock.patch.object(sx, "put", fake_put)
        put_patch.start()
        self.addCleanup(put_patch.stop)

    def set_key(self, key_b64):
        self.env_file.write_text(f"X_FEED_KEY={key_b64}\n", encoding="utf-8")

    def main(self, *args):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            code = sx.main(["--in", str(self.src), "--state", str(self.state), *args])
        return code, buf.getvalue()


class PendingTest(Files):
    """올릴지 가르기(표준 라이브러리만, 매시간 작업이 쓴다)."""

    def record(self, plain, key_b64=KEY_A):
        sx.write_state(self.state, plain, sx.parse_key(key_b64))

    def test_no_source_is_nothing_to_do(self):
        self.assertIsNone(sx.pending(self.src, self.state, self.env_file))

    def test_skip_conditions(self):
        plain = feed_bytes()
        self.src.write_bytes(plain)
        self.assertEqual(sx.pending(self.src, self.state, self.env_file), "올린 기록 없음")
        self.record(plain)
        self.assertIsNone(sx.pending(self.src, self.state, self.env_file))          # 같은 평문·같은 열쇠
        self.src.write_bytes(feed_bytes("바뀐 요약"))
        self.assertEqual(sx.pending(self.src, self.state, self.env_file), "새 x-feed.json")
        self.record(self.src.read_bytes())
        self.set_key(KEY_B)
        self.assertEqual(sx.pending(self.src, self.state, self.env_file), "열쇠가 바뀜")
        self.set_key("")
        self.assertIsNone(sx.pending(self.src, self.state, self.env_file))          # 열쇠가 없으면 평문만 견준다
        self.state.write_text("{깨짐", encoding="utf-8")
        self.assertEqual(sx.pending(self.src, self.state, self.env_file), "올린 기록 없음")

    def test_state_has_hash_only(self):
        plain = feed_bytes()
        self.record(plain)
        state = json.loads(self.state.read_text(encoding="utf-8"))
        self.assertEqual(sorted(state), ["keyCheck", "path", "plainSha256", "uploadedAt"])
        self.assertEqual(state["plainSha256"], hashlib.sha256(plain).hexdigest())
        text = self.state.read_text(encoding="utf-8")
        self.assertNotIn(SUMMARY, text)
        self.assertNotIn(KEY_A, text)
        self.assertNotIn("example", text)


@need_crypto
class MainTest(Files):
    def test_upload_then_skip_then_force(self):
        plain = feed_bytes()
        self.src.write_bytes(plain)
        code, out = self.main()
        self.assertEqual(code, 0, out)
        self.assertIn("봉인해 올림(올린 기록 없음)", out)
        self.assertEqual(len(self.puts), 1)
        path, text, message = self.puts[0]
        self.assertEqual(path, "x/feed.json")
        self.assertEqual(sx.open_sealed(json.loads(text), KEY_A), plain)   # 올린 글이 그대로 풀린다
        self.assertEqual(message, "data: X 피드(봉인)")                   # 시각·개수 같은 평문 정보 없음
        for leak in (KEY_A, SUMMARY):
            self.assertNotIn(leak, out)
            self.assertNotIn(leak, text)
        code, out = self.main()
        self.assertEqual((code, len(self.puts)), (0, 1))
        self.assertIn("그대로", out)
        code, out = self.main("--force")
        self.assertEqual((code, len(self.puts)), (0, 2))
        self.assertNotEqual(self.puts[0][1], self.puts[1][1])                # 매번 새 nonce

    def test_changed_plain_or_key_uploads_again(self):
        self.src.write_bytes(feed_bytes())
        self.main()
        self.src.write_bytes(feed_bytes("바뀐 요약"))
        code, out = self.main()
        self.assertEqual((code, len(self.puts)), (0, 2))
        self.assertIn("새 x-feed.json", out)
        self.set_key(KEY_B)
        code, out = self.main()
        self.assertEqual((code, len(self.puts)), (0, 3))
        self.assertIn("열쇠가 바뀜", out)
        self.assertEqual(sx.open_sealed(json.loads(self.puts[-1][1]), KEY_B), feed_bytes("바뀐 요약"))

    def test_dry_run_neither_uploads_nor_records(self):
        self.src.write_bytes(feed_bytes())
        code, out = self.main("--dry-run")
        self.assertEqual(code, 0, out)
        self.assertIn("되풀기 일치", out)
        self.assertIn("실제로는 올림", out)
        self.assertEqual(self.puts, [])
        self.assertFalse(self.state.exists())
        self.main()
        code, out = self.main("--dry-run")
        self.assertIn("실제로는 건너뜀", out)
        self.assertEqual(len(self.puts), 1)

    def test_key_problems_exit_nonzero_without_upload(self):
        self.src.write_bytes(feed_bytes())
        for key, why in (("", "없음"), (base64.b64encode(bytes(16)).decode(), "16바이트"), ("@@@@", "base64")):
            self.set_key(key)
            code, out = self.main()
            self.assertEqual(code, sx.EXIT_KEY, out)
            self.assertIn("실패(올리지 않음)", out)
            self.assertIn(why, out)
        self.assertEqual(self.puts, [])
        self.assertFalse(self.state.exists())

    def test_input_problems_exit_nonzero_without_upload(self):
        code, out = self.main()
        self.assertEqual(code, sx.EXIT_INPUT)
        self.assertIn("입력 파일이 없음", out)
        for raw in (b"{", json.dumps({"items": [], "visibility": "local-only", "posts": []}).encode(),
                    feed_bytes(listId="123"), feed_bytes(top=[{"id": "1", "text": "원문"}])):
            self.src.write_bytes(raw)
            code, out = self.main()
            self.assertEqual(code, sx.EXIT_INPUT, out)
        self.assertEqual(self.puts, [])

    def test_upload_failure_keeps_no_record(self):
        self.src.write_bytes(feed_bytes())
        self.put_error = RuntimeError("x/feed.json 올리기 실패: HTTP 502")
        code, out = self.main()
        self.assertEqual(code, sx.EXIT_UPLOAD)
        self.assertIn("올리기 실패", out)
        self.assertFalse(self.state.exists())             # 다음 실행에 다시 올린다
        self.put_error = None
        code, out = self.main()
        self.assertEqual((code, len(self.puts)), (0, 1))

    def test_self_check_blocks_upload(self):
        self.src.write_bytes(feed_bytes())
        with mock.patch.object(sx, "open_sealed", lambda obj, key: b"different"):
            code, out = self.main()
        self.assertEqual(code, sx.EXIT_SEAL)
        self.assertIn("되풀어 보니", out)
        self.assertEqual(self.puts, [])


if __name__ == "__main__":
    unittest.main()
