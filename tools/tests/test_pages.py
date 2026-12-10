"""tools/pages.py 시험(네트워크·gh 없이). gh 와 raw 읽기를 가짜로 바꾼다.

    python -X utf8 -m unittest discover -s tools/tests -v
"""

import base64
import contextlib
import io
import json
import sys
import unittest
from pathlib import Path
from unittest import mock

TOOLS = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOLS))
import pages  # noqa: E402
import explain  # noqa: E402


def meta(text=None, size=None, encoding="base64", sha="abc"):
    """Contents API 응답 흉내. text 가 None 이면 1MB 넘는 파일처럼 content 를 비운다."""
    if text is None:
        return json.dumps({"sha": sha, "size": size, "encoding": "none", "content": ""})
    raw = text.encode("utf-8")
    return json.dumps({"sha": sha, "size": len(raw) if size is None else size, "encoding": encoding,
                       "content": base64.b64encode(raw).decode()})


class FakeGh:
    def __init__(self, get, raw=None):
        self.get, self.raw = get, raw
        self.calls, self.raw_calls, self.puts = [], 0, []

    def gh(self, *args, input_=None, timeout=None):
        self.calls.append(args)
        if "PUT" in args:
            self.puts.append(json.loads(input_))
            return 0, "{}", ""
        return self.get

    def raw_bytes(self, path):
        self.raw_calls += 1
        return self.raw


@contextlib.contextmanager
def fake(get, raw=None):
    f = FakeGh(get, raw)
    with mock.patch.object(pages, "gh", f.gh), mock.patch.object(pages, "raw_bytes", f.raw_bytes):
        yield f


BIG = 1_355_294


class CurrentTest(unittest.TestCase):
    def test_보통_파일(self):
        with fake((0, meta("안녕"), "")) as f:
            self.assertEqual(pages.current("a.json"), ("abc", "안녕"))
            self.assertEqual(f.raw_calls, 0)

    def test_큰_파일은_raw로_읽음(self):
        body = ("가" * (BIG // 3)).encode("utf-8")
        with fake((0, meta(None, size=len(body)), ""), raw=body) as f:
            sha, text = pages.current("explain.json")
            self.assertEqual((sha, len(text.encode("utf-8"))), ("abc", len(body)))
            self.assertEqual(f.raw_calls, 1)

    def test_큰_파일_raw_실패면_예외(self):
        with fake((0, meta(None, size=BIG), ""), raw=None):
            with self.assertRaises(RuntimeError):
                pages.current("explain.json")

    def test_큰_파일_길이가_다르면_예외(self):
        with fake((0, meta(None, size=BIG), ""), raw=b"x" * 10):
            with self.assertRaises(RuntimeError):
                pages.current("explain.json")

    def test_없는_파일(self):
        with fake((1, "", "gh: Not Found (HTTP 404)")):
            self.assertEqual(pages.current("x.json"), (None, None))

    def test_빈_파일(self):
        with fake((0, meta(""), "")):
            self.assertEqual(pages.current("e.json"), ("abc", ""))

    def test_목록_응답은_예외(self):
        with fake((0, "[]", "")):
            with self.assertRaises(RuntimeError):
                pages.current("dir")

    def test_네트워크_오류는_예외(self):
        with fake((1, "", "connection reset")):
            with self.assertRaises(RuntimeError):
                pages.current("a.json")


class PutTest(unittest.TestCase):
    def test_같은_내용이면_안_올림(self):
        with fake((0, meta("같음"), "")) as f:
            self.assertFalse(pages.put("a.json", "같음", "m"))
            self.assertEqual(f.puts, [])

    def test_큰_파일을_못_읽으면_올리지_않음(self):
        with fake((0, meta(None, size=BIG), ""), raw=None) as f:
            with self.assertRaises(RuntimeError):
                pages.put("explain.json", "{}", "m")
            self.assertEqual(f.puts, [])

    def test_경고_뒤_올림(self):
        err = io.StringIO()
        with fake((0, meta("옛"), "")) as f, contextlib.redirect_stderr(err):
            self.assertTrue(pages.put("a.json", "x" * (pages.WARN_BYTES + 1), "m"))
        self.assertEqual(len(f.puts), 1)
        self.assertIn("경고", err.getvalue())

    def test_너무_크면_거절(self):
        with fake((0, meta("옛"), "")) as f:
            with self.assertRaises(RuntimeError):
                pages.put("a.json", "x" * (pages.HARD_BYTES + 1), "m")
            self.assertEqual(f.puts, [])
            self.assertEqual(f.calls, [])


class DumpStoreTest(unittest.TestCase):
    def store(self, n, size=2000):
        return {"version": 1, "items": {f"id{i:03d}": {"generatedAt": f"2026-12-{1 + i // 40:02d}T{i % 24:02d}:00",
                                                         "oneLine": "가" * size} for i in range(n)}}

    def test_작으면_그대로(self):
        s = self.store(10)
        text, dropped = explain.dump_store(s)
        self.assertEqual(dropped, 0)
        self.assertEqual(len(json.loads(text)["items"]), 10)

    def test_크면_오래된_것부터_빼서_한도_안으로(self):
        s = self.store(300)                   # 300 × 약 6KB ≈ 1.8MB
        newest = max(s["items"], key=lambda k: s["items"][k]["generatedAt"])
        oldest = min(s["items"], key=lambda k: s["items"][k]["generatedAt"])
        text, dropped = explain.dump_store(s, budget=850_000)
        self.assertLessEqual(len(text.encode("utf-8")), 850_000)
        kept = json.loads(text)["items"]
        self.assertGreater(dropped, 0)
        self.assertIn(newest, kept)
        self.assertNotIn(oldest, kept)
        self.assertEqual(len(kept) + dropped, 300)


if __name__ == "__main__":
    unittest.main()
