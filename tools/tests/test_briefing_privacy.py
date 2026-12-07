"""tools/briefing_api.py 의 X 원문 차단·'해 보기' 검사·비용 집계 시험(네트워크·API·X 없이, 지어낸 견본만).

    python -X utf8 -m unittest discover -s tools/tests -v

실제 X 글을 넣지 않는다. 계정·글·주소는 모두 지어낸 것이다(sample_*, example.*).
"""

import contextlib
import io
import json
import os
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

TOOLS = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOLS))
import briefing_api as b  # noqa: E402

DATE = "2026-12-08"
POST_URL = "https://x.com/SampleDev/status/1234567890"
POST = ("We just shipped a brand new open source agent runtime that lets you run hundreds of coding agents "
        "in parallel on a single laptop without any cloud bills at all")
AUX = "https://tool.example.dev"


def x_input(text=POST, links=(AUX,)):
    return {"path": "견본", "generatedAt": f"{DATE}T08:30:00+09:00", "window": {}, "total": 1, "posts": [
        {"n": 1, "url": POST_URL, "handle": "SampleDev", "createdAt": "2026-12-07T23:00:00Z", "likes": 10,
         "reposts": 1, "replies": 0, "views": 100, "links": list(links), "quotedUrl": None, "text": text}]}


def submission(what="에이전트 실행기", links=(POST_URL,), try_it="", name="Sample Runtime", watch=()):
    return {"headline": ["견본 한 줄"], "headlineShort": ["견본"],
            "tryNow": [{"name": name, "summary": "견본 요약", "what": what, "tryIt": try_it, "note": "",
                        "links": list(links)}],
            "watch": list(watch), "reference": [], "trending": [], "unchecked": []}


def ctx_with(x=None, fetched=(), searched=(), texts=(), feed=()):
    c = b.make_ctx(DATE, None, [], set(feed), x)
    c["evidence"] = {"fetched": set(fetched), "searched": set(searched), "texts": list(texts)}
    return c


def run_main(argv, env=None):
    """briefing_api.main() 을 이 프로세스에서 돌린다 → (종료 코드, 표준 출력, 표준 오류)."""
    out, err = io.StringIO(), io.StringIO()
    env = dict(env or {})
    with mock.patch.object(sys, "argv", ["briefing_api.py", *argv]), mock.patch.dict(os.environ, env), \
            mock.patch.object(b, "load_local_env", lambda path=None: []), \
            contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):   # 저장소 .env(키)는 읽지 않는다
        if "GITHUB_ACTIONS" not in env:
            os.environ.pop("GITHUB_ACTIONS", None)
        code = b.main()
    return code, out.getvalue(), err.getvalue()


class Files(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())        # 저장소 밖(임시 폴더)
        self.feed = self.tmp / "feed.json"
        self.feed.write_text(json.dumps({"generatedAt": f"{DATE}T00:00:00Z", "sources": []}), encoding="utf-8")
        self.pages = self.tmp / "pages"
        (self.pages / "briefing").mkdir(parents=True)
        self.xfile = self.tmp / "x-briefing-input.json"
        self.xfile.write_text(json.dumps({"generatedAt": f"{DATE}T08:30:00+09:00", "visibility": "local-only",
                                          "posts": [{"url": POST_URL, "text": POST, "rank": 1, "handle": "SampleDev"}]}),
                              encoding="utf-8")
        self.local = ["--date", DATE, "--feed", str(self.feed), "--pages-dir", str(self.pages)]


class PublicCiTest(Files):
    """공개 Actions(GITHUB_ACTIONS=true)에서는 X 입력을 쓰지 않는다."""

    def test_x_input_flag_refused_without_api(self):
        code, _, err = run_main([*self.local, "--x-input", str(self.xfile), "--dry-run"], {"GITHUB_ACTIONS": "true"})
        self.assertEqual(code, b.EXIT_NO_API)
        self.assertIn("공개 Actions 에서는 X 입력을 쓰지 않는다", err)

    def test_default_x_input_ignored(self):
        with mock.patch.object(b, "X_INPUT_DEFAULT", self.xfile), \
                mock.patch.object(b, "load_x_input", side_effect=AssertionError("Actions 에서 X 입력을 읽음")):
            code, out, err = run_main([*self.local, "--dry-run"], {"GITHUB_ACTIONS": "true"})
        self.assertEqual(code, 0, err)
        self.assertIn("X 입력 없음", out)
        self.assertNotIn("agent runtime", out + err)

    def test_response_record_with_x_input_refused(self):
        rec = self.tmp / "run.json"
        rec.write_text(json.dumps({"date": DATE, "xInput": x_input(), "responses": [{"content": []}]}),
                       encoding="utf-8")
        code, _, err = run_main(["--from-response", str(rec)], {"GITHUB_ACTIONS": "true"})
        self.assertNotEqual(code, 0)
        self.assertIn("공개 Actions 에서 다루지 않는다", err)
        self.assertNotIn("agent runtime", err)

    def test_dotenv_not_read_in_actions(self):
        env_file = self.tmp / ".env"
        env_file.write_text("BRIEFING_MODEL=should-not-load\n", encoding="utf-8")
        with mock.patch.dict(os.environ, {"GITHUB_ACTIONS": "true"}):
            os.environ.pop("BRIEFING_MODEL", None)
            self.assertEqual(b.load_local_env(env_file), [])
            self.assertNotIn("BRIEFING_MODEL", os.environ)


class LocalPathTest(Files):
    """X 원문이 든 요청 본문·응답 기록은 git 작업 트리 밖에만 쓴다."""

    def test_input_only_inside_repo_refused(self):
        target = TOOLS / "tests" / "req-should-not-exist.json"
        code, _, err = run_main([*self.local, "--x-input", str(self.xfile), "--input-only", str(target)])
        self.assertEqual(code, b.EXIT_NO_API)
        self.assertIn("git 작업 트리 안에 쓰지 않는다", err)
        self.assertFalse(target.exists())

    def test_input_only_outside_repo_ok(self):
        target = self.tmp / "req.json"
        code, out, _ = run_main([*self.local, "--x-input", str(self.xfile), "--input-only", str(target)])
        self.assertEqual(code, 0)
        self.assertIn("[X1] @SampleDev", json.loads(target.read_text(encoding="utf-8"))["messages"][0]["content"])
        self.assertNotIn("agent runtime", out)            # 화면에는 원문을 찍지 않는다

    def test_guard_local_path(self):
        with self.assertRaises(b.Failed):
            b.guard_local_path(TOOLS / "run.json", "응답 기록")
        self.assertEqual(b.guard_local_path(self.tmp / "run.json", "응답 기록"), self.tmp / "run.json")
        with mock.patch.dict(os.environ, {"GITHUB_ACTIONS": "true"}), self.assertRaises(b.Failed):
            b.guard_local_path(self.tmp / "run.json", "응답 기록")


class VerbatimTest(unittest.TestCase):
    """결과가 X 원문을 그대로 옮겼는지(40자·6낱말 경계, 가져온 원문 예외)."""

    X = [(1, POST)]

    def hits(self, briefing, fetched=()):
        return b.verbatim_hits(briefing, self.X, fetched)

    def test_boundaries(self):
        seg40 = "you run hundreds of coding agents in par"                          # 원문과 40자 겹침, 8낱말
        self.assertEqual(len(seg40), 40)
        tail = "X 견본 설명을 덧붙인다"                                               # 원문의 다음 글자와 다르게 끝난다
        self.assertEqual(self.hits({"watch": [{"text": seg40 + tail}]}), [("$.watch[0].text", 1, 40)])
        self.assertEqual(self.hits({"watch": [{"text": seg40[:-1] + tail}]}), [])   # 39자
        long_word = [(2, "Introducing supercalifragilisticexpialidocious-agent-runtime-v2 today")]
        v = {"watch": [{"text": "supercalifragilisticexpialidocious-agent-runtime-v2 를 소개했다"}]}
        self.assertEqual(b.verbatim_hits(v, long_word), [])                          # 50자 넘게 겹쳐도 1낱말
        self.assertEqual(self.hits({"watch": [{"text": "노트북 한 대에서 코딩 에이전트 수백 개를 돌리는 실행기다."}]}), [])

    def test_links_and_names_not_checked(self):
        self.assertEqual(self.hits({"watch": [{"links": [POST], "title": POST}]}), [])

    def test_text_also_in_fetched_source_is_not_x_copy(self):
        title = "lets you run hundreds of coding agents in parallel on a single laptop"
        page = f"Sample Runtime docs. {title}. Install with pip."
        self.assertTrue(self.hits({"watch": [{"name": "x", "text": title}]}))
        self.assertEqual(self.hits({"watch": [{"name": "x", "text": title}]}, [page]), [])
        # 가져온 원문에 있는 부분을 가린 뒤에도 X 에서만 옮긴 다른 부분이 있으면 잡는다
        other = "without any cloud bills at all for the whole team"   # 원문 끝 + 덧붙임(가져온 문서에는 없음)
        post2 = POST + " for the whole team"
        hits = b.verbatim_hits({"watch": [{"text": f"{title}. {other}"}]}, [(1, post2)], [page])
        self.assertEqual(len(hits), 1)
        self.assertGreaterEqual(hits[0][2], b.VERBATIM_CHARS)

    def test_try_it_exception(self):
        cmd = "run hundreds of coding agents in parallel on a single laptop --flag"
        self.assertTrue(self.hits({"tryNow": [{"tryIt": cmd}]}))
        self.assertEqual(self.hits({"tryNow": [{"tryIt": cmd}]}, [f"Usage: {cmd}"]), [])

    def test_review_problem_has_no_original_text(self):
        copied = "작성자 말: lets you run hundreds of coding agents in parallel on a single laptop 라고 한다."
        _, _, problems = b.review(submission(what=copied), ctx_with(x_input()))
        self.assertTrue(any("[X1]" in p and "그대로 겹친다" in p for p in problems), problems)
        self.assertFalse(any("hundreds" in p or "laptop" in p for p in problems))


class TryItTest(unittest.TestCase):
    """'해 보기' 명령의 주소는 web_fetch 로 연 주소·수집기 목록 주소로만 믿는다(X 글·X 글이 단 링크·검색 결과는 아님)."""

    PIPE = f"curl -fsSL {AUX}/install.sh | sh"

    def try_it_after(self, ctx, links=(POST_URL, AUX), cmd=None):
        out, warnings, problems = b.review(submission(links=links, try_it=cmd or self.PIPE), ctx)
        self.assertEqual(problems, [])
        return out["tryNow"][0].get("tryIt", ""), warnings

    def test_x_post_and_its_link_do_not_vouch_for_script(self):
        kept, warnings = self.try_it_after(ctx_with(x_input()))
        self.assertEqual(kept, "")
        self.assertTrue(any("'해 보기'를 비움" in w for w in warnings), warnings)

    def test_search_result_does_not_vouch(self):
        kept, _ = self.try_it_after(ctx_with(x_input(), searched={AUX}))
        self.assertEqual(kept, "")

    def test_fetched_source_vouches(self):
        kept, _ = self.try_it_after(ctx_with(x_input(), fetched={AUX}))
        self.assertEqual(kept, self.PIPE)

    def test_command_in_fetched_text_vouches(self):
        kept, _ = self.try_it_after(ctx_with(x_input(), texts=[f"Install: {self.PIPE}"]))
        self.assertEqual(kept, self.PIPE)

    def test_feed_repo_vouches_for_raw_github(self):
        repo = "https://github.com/sample-org/sample-runtime"
        cmd = "curl -fsSL https://raw.githubusercontent.com/sample-org/sample-runtime/main/install.sh | sh"
        kept, _ = self.try_it_after(ctx_with(feed={repo}), links=(repo,), cmd=cmd)
        self.assertEqual(kept, cmd)

    def test_fetched_x_post_still_not_trusted(self):
        cmd = "curl -fsSL https://x.com/SampleDev/install.sh | sh"
        kept, _ = self.try_it_after(ctx_with(x_input(), fetched={POST_URL}), links=(POST_URL,), cmd=cmd)
        self.assertEqual(kept, "")

    def test_x_post_link_still_counts_as_item_evidence(self):
        out, _, problems = b.review(submission(links=(POST_URL, AUX)), ctx_with(x_input()))
        self.assertEqual(problems, [])
        self.assertEqual(out["tryNow"][0]["links"], [POST_URL, AUX])


def fake_anthropic():
    """run_api 가 쓰는 SDK 오류 종류만 흉내 낸 모듈."""
    m = types.ModuleType("anthropic")

    class APIError(Exception):
        pass

    class APIStatusError(APIError):
        def __init__(self, msg, status_code, type_=None):
            super().__init__(msg)
            self.status_code, self.type = status_code, type_

    class APIConnectionError(APIError):
        pass

    m.APIError, m.APIStatusError, m.APIConnectionError = APIError, APIStatusError, APIConnectionError
    m.BadRequestError = type("BadRequestError", (APIStatusError,), {})
    m.RateLimitError = type("RateLimitError", (APIStatusError,), {})
    m.InternalServerError = type("InternalServerError", (APIStatusError,), {})
    return m


class FakeStream:
    def __init__(self, error, snapshot):
        self.error, self.snapshot = error, snapshot

    @property
    def current_message_snapshot(self):
        snap = self.snapshot
        return types.SimpleNamespace(to_dict=lambda mode="json": snap)

    def get_final_message(self):
        raise self.error


class FakeClient:
    def __init__(self, on_enter=None, stream=None):
        self.on_enter, self.stream_obj = on_enter, stream
        self.beta = types.SimpleNamespace(messages=types.SimpleNamespace(stream=self._stream))

    @contextlib.contextmanager
    def _stream(self, **req):
        if self.on_enter:
            raise self.on_enter
        yield self.stream_obj


class CostAccountingTest(unittest.TestCase):
    """스트림이 열린 뒤 다시 보내지 않는 오류로 끝나면 비용 없음(종료 코드 3)으로 치지 않는다."""

    def run_api(self, client, anthropic):
        cfg = b.Config()
        cost = b.Cost(cfg.model)
        params = b.build_request(cfg, "시스템", "사용자")
        with mock.patch.dict(sys.modules, {"anthropic": anthropic}), contextlib.redirect_stderr(io.StringIO()), \
                self.assertRaises(b.Failed):
            b.run_api(client, params, cfg, ctx_with(), cost, lambda rd: None)
        return cost

    def test_mid_stream_error_counts_as_spent(self):
        a = fake_anthropic()
        err = a.APIStatusError("invalid_request_error mid-stream", 200, "invalid_request_error")
        snap = {"model": "claude-opus-5-5", "usage": {"input_tokens": 50000, "output_tokens": 10}}
        cost = self.run_api(FakeClient(stream=FakeStream(err, snap)), a)
        self.assertEqual(cost.requests, 1)
        self.assertGreater(cost.usd, 0)

    def test_mid_stream_bad_request_counts_as_spent(self):
        a = fake_anthropic()
        cost = self.run_api(FakeClient(stream=FakeStream(a.BadRequestError("bad", 400), None)), a)
        self.assertEqual(cost.requests, 1)

    def test_rejected_at_start_is_not_spent(self):
        a = fake_anthropic()
        cost = self.run_api(FakeClient(on_enter=a.APIStatusError("auth", 401, "authentication_error")), a)
        self.assertEqual((cost.requests, cost.uncertain), (0, 0))


class UploadExitTest(unittest.TestCase):
    """검사는 통과했고 올리기만 실패하면 종료 코드 4, 결과는 --out-dir 에 남는다(tick 이 API 없이 다시 올린다)."""

    def test_upload_failure_exit_code(self):
        tmp = Path(tempfile.mkdtemp())
        feed = tmp / "feed.json"
        feed.write_text(json.dumps({"generatedAt": f"{DATE}T00:00:00Z", "sources": []}), encoding="utf-8")
        briefing, _, problems = b.review(submission(links=("https://example.com/a",)),
                                         ctx_with(fetched={"https://example.com/a"}))
        self.assertEqual(problems, [])

        def failing_publish(br, pages_dir):
            raise b.Failed("gh-pages 올리기 실패: 연결 끊김")
        pages = tmp / "pages"
        (pages / "briefing").mkdir(parents=True)
        with mock.patch.object(b, "make_client", lambda: object()), \
                mock.patch.object(b, "run_api", lambda *a, **k: ({}, briefing, [], [])), \
                mock.patch.object(b, "already_published", lambda d, p: False), \
                mock.patch.object(b, "publish", failing_publish):
            code, out, err = run_main(["--date", DATE, "--feed", str(feed), "--pages-dir", str(pages), "--no-x",
                                       "--out-dir", str(tmp)])
        self.assertEqual(code, b.EXIT_UPLOAD, err)
        self.assertIn("올리기만 실패", err)
        saved = json.loads((tmp / f"briefing-{DATE}.json").read_text(encoding="utf-8"))
        self.assertEqual(saved, briefing)


if __name__ == "__main__":
    unittest.main()
