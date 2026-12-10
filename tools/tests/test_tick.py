"""tools/tick.py 시험(네트워크·gh·API·X 없이). gh-pages 는 사전으로 흉내 내고, 바깥 실행(run)은 가짜로 바꾼다.

    python -X utf8 -m unittest discover -s tools/tests -v
"""

import contextlib
import datetime as dt
import hashlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOLS))
import tick as t  # noqa: E402

KST = t.KST
TODAY = "2026-12-08"


def api_briefing(date=TODAY, **extra):
    """briefing_api.review 와 같은 방식으로 sourceHash 를 단 견본(지어낸 내용)."""
    b = {"title": f"AI·코딩 아침 브리핑 — {date} (화)", "date": date, "headline": ["견본 한 줄"],
         "tryNow": [], "watch": [{"name": "견본", "text": "견본 설명.", "links": ["https://example.com/a"]}],
         "reference": [], "trending": [], "unchecked": [], "version": 1}
    b.update(extra)
    b["sourceHash"] = hashlib.sha256(json.dumps(b, ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:12]
    return b


def md_briefing(date=TODAY):
    """publish_briefing 처럼 md 파일 해시를 sourceHash 로 단 견본."""
    b = api_briefing(date)
    b["sourceHash"] = hashlib.sha256(b"# md").hexdigest()[:12]
    return b


def text_of(b):
    return json.dumps(b, ensure_ascii=False, indent=1)


class TickBase(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.saved = {k: getattr(t, k) for k in ("STATE", "LOCK", "RUNS_DIR", "X_LOG", "X_COLLECT", "BRIEFING_PY",
                                                  "BRIEFING_DIR", "current", "put", "todays_runs", "run",
                                                  "feed_age_hours", "X_FEED_SRC", "X_FEED_STATE", "X_FEED_ENV")}
        # 앱용 X 피드: 진짜 x-feed.json·올린 기록·저장소 .env(열쇠)를 읽지 않게 임시 폴더로(파일이 없으면 올릴 것 없음)
        t.X_FEED_SRC = self.tmp / "x-feed.json"
        t.X_FEED_STATE = self.tmp / "x-feed-sealed.json"
        t.X_FEED_ENV = self.tmp / ".env"
        self.saved_key = os.environ.pop("X_FEED_KEY", None)
        t.STATE = self.tmp / "tick-state.json"
        t.LOCK = self.tmp / "tick.lock"
        t.RUNS_DIR = self.tmp / "runs"
        t.X_LOG = self.tmp / "collect.log"
        t.X_COLLECT = self.tmp / "x_collect.py"
        t.X_COLLECT.write_text("#", encoding="utf-8")
        t.BRIEFING_PY = self.tmp / "python.exe"
        t.BRIEFING_PY.write_text("", encoding="utf-8")
        t.BRIEFING_DIR = self.tmp / "vault"
        t.BRIEFING_DIR.mkdir()
        self.pages = {}           # gh-pages 흉내: 경로 → 글
        self.puts = []
        self.pages_down = False
        self.calls = []
        self.codes = []           # briefing_api 종료 코드 차례
        self.runs = []            # Actions 실행 목록

        def current(path):
            if self.pages_down:
                raise RuntimeError("연결 실패")
            return ("sha" if path in self.pages else None), self.pages.get(path)

        def put(path, text, message):
            if self.pages_down:
                raise RuntimeError("연결 실패")
            self.puts.append(path)
            changed = self.pages.get(path) != text
            self.pages[path] = text
            return changed

        def run(args, timeout=1800):
            names = [Path(str(a)).name for a in args]
            self.calls.append((names, timeout))
            if "x_collect.py" in names:
                t.X_LOG.write_text("2026-12-08T08:31 mode=run exit=0 kept=30\n", encoding="utf-8")
                return 0, "계정 이름이 섞인 화면 출력"
            if "briefing_api.py" in names:
                code = self.codes.pop(0)
                if code == 4:   # 검사는 통과했고 올리기만 실패: --out-dir 에 결과가 있다
                    t.RUNS_DIR.mkdir(parents=True, exist_ok=True)
                    (t.RUNS_DIR / f"briefing-{TODAY}.json").write_text(text_of(api_briefing()), encoding="utf-8")
                return code, " 비용: 요청 3번 → 추정 $1.20\n" + ("" if code == 0 else "실패(올리지 않음): 견본\n")
            if "publish_briefing.py" in names:
                return 0, f"{TODAY} 브리핑 올림"
            return 0, ""

        t.current, t.put, t.run = current, put, run
        t.todays_runs = lambda today: self.runs

    def tearDown(self):
        for k, v in self.saved.items():
            setattr(t, k, v)
        if self.saved_key is not None:
            os.environ["X_FEED_KEY"] = self.saved_key

    def at(self, h, m):
        return dt.datetime(2026, 12, 8, h, m, tzinfo=KST)

    def step(self, h, m, budget_min=50):
        return t.briefing_step(self.at(h, m), dt.datetime.now(KST) + dt.timedelta(minutes=budget_min))

    def api_calls(self):
        return [c for c in self.calls if "briefing_api.py" in c[0]]

    def vault_calls(self):
        return [c for c in self.calls if "publish_briefing.py" in c[0]]

    def orca(self, text="# 오늘 브리핑\n"):
        (t.BRIEFING_DIR / f"{TODAY}.md").write_text(text, encoding="utf-8")


class BriefingStepTest(TickBase):
    def test_before_morning_waits(self):
        r = self.step(1, 30)
        self.assertIn("아직 없음", r)
        self.assertEqual(self.calls, [])

    def test_morning_success_records_spent(self):
        self.codes = [0]
        r = self.step(8, 30)
        self.assertIn("종료 코드 0", r)
        day = json.loads(t.STATE.read_text(encoding="utf-8"))[TODAY]
        self.assertEqual(day["local"][0]["code"], 0)
        self.assertTrue(day["local"][0]["spent"])

    def test_spent_failure_falls_back_to_vault_within_budget(self):
        self.orca()
        self.codes = [1]
        r = self.step(8, 30)
        self.assertIn("API 를 쓰고 실패", r)
        self.assertEqual(len(self.vault_calls()), 1)
        self.assertLessEqual(self.vault_calls()[0][1], 300)
        self.calls.clear()
        self.step(9, 30)
        self.assertEqual(self.api_calls(), [])   # 같은 날 API 를 다시 쓰지 않는다

    def test_vault_fallback_deferred_when_time_short(self):
        self.orca()
        state = {TODAY: {"local": [{"at": "2026-12-08T08:30", "code": 1, "spent": True}]}}
        t.save_state(state, TODAY)
        r = t.briefing_step(self.at(9, 30), dt.datetime.now(KST) + dt.timedelta(seconds=30))
        self.assertIn("다음 시간에 대신 올림", r)
        self.assertEqual(self.vault_calls(), [])

    def test_upload_failed_is_republished_without_api(self):
        self.orca()
        self.codes = [4]
        r = self.step(8, 30)
        self.assertIn("다음 시간에 API 없이 다시 올림", r)
        self.assertEqual(self.vault_calls(), [])    # 같은 GitHub 받침으로 덮지 않는다
        day = json.loads(t.STATE.read_text(encoding="utf-8"))[TODAY]
        self.assertTrue(day["local"][0]["spent"])
        self.calls.clear()
        r = self.step(9, 30)
        self.assertIn("API 없이 다시 올림", r)
        self.assertEqual(self.calls, [])            # API·받침 실행 없음
        self.assertEqual(self.puts, [f"briefing/{TODAY}.json", "briefing/latest.json"])
        self.assertEqual(json.loads(self.pages[f"briefing/{TODAY}.json"]), api_briefing())

    def test_republish_failure_keeps_fallback(self):
        self.orca()
        t.RUNS_DIR.mkdir(parents=True)
        (t.RUNS_DIR / f"briefing-{TODAY}.json").write_text(text_of(api_briefing()), encoding="utf-8")
        t.save_state({TODAY: {"local": [{"at": "2026-12-08T08:30", "code": 4, "spent": True}]}}, TODAY)
        real_put = t.put

        def flaky_put(path, text, message):
            raise RuntimeError("HTTP 502")
        t.put = flaky_put
        r = self.step(9, 30)
        t.put = real_put
        self.assertIn("다시 올리지 못함", r)
        self.assertEqual(len(self.vault_calls()), 1)   # 다시 올리기가 안 되면 받침으로 간다
        self.assertEqual(self.api_calls(), [])

    def test_saved_result_rejected_if_not_api_version_or_private(self):
        t.RUNS_DIR.mkdir(parents=True)
        path = t.RUNS_DIR / f"briefing-{TODAY}.json"
        for b, why in ((md_briefing(), "briefing_api 판이 아니라"), (api_briefing(date="2026-12-07"), "briefing_api 판이 아니라"),
                       (api_briefing(unchecked=["보관함에 있는 파일을 봤다."]), "개인 맥락")):
            path.write_text(text_of(b), encoding="utf-8")
            ok, line = t.republish_saved(TODAY)
            self.assertFalse(ok)
            self.assertIn(why, line)
        self.assertEqual(self.puts, [])
        # 결과 파일이 있으면 실행 기록이 없어도 API 를 쓴 날로 친다(다시 만들지 않는다)
        self.codes = [0]
        r = self.step(8, 30)
        self.assertEqual(self.api_calls(), [])
        self.assertIn("다시 만들지 않음", r)

    def test_existing_fixes_stale_latest(self):
        self.pages[f"briefing/{TODAY}.json"] = text_of(md_briefing())
        self.pages["briefing/latest.json"] = text_of(md_briefing("2026-12-07"))
        r = self.step(10, 30)
        self.assertIn("latest.json 이 2026-12-07 이라", r)
        self.assertEqual(self.pages["briefing/latest.json"], self.pages[f"briefing/{TODAY}.json"])
        self.puts.clear()
        r = self.step(11, 30)
        self.assertNotIn("latest", r)
        self.assertEqual(self.puts, [])

    def test_unreadable_gh_pages_skips(self):
        self.pages_down = True
        r = self.step(8, 30)
        self.assertIn("건너뜀", r)
        self.assertEqual(self.calls, [])


class VaultCopyTest(TickBase):
    def test_md_version_never_copied_even_if_md_changed(self):
        self.orca("# 고친 뒤\n")
        r = t.save_vault_copy(md_briefing())
        self.assertIn("사본 안 씀", r)
        self.assertEqual(sorted(p.name for p in t.BRIEFING_DIR.iterdir()), [f"{TODAY}.md"])

    def test_api_version_copied_next_to_orca(self):
        self.orca()
        r = t.save_vault_copy(api_briefing())
        self.assertIn(f"{TODAY}-api.md", r)
        self.assertTrue((t.BRIEFING_DIR / f"{TODAY}-api.md").exists())

    def test_api_version_copied_alone(self):
        r = t.save_vault_copy(api_briefing())
        self.assertIn(f"{TODAY}.md 씀", r)

    def test_is_api_version(self):
        self.assertTrue(t.is_api_version(api_briefing()))
        self.assertTrue(t.is_api_version(json.loads(text_of(api_briefing()))))   # 올린 JSON 을 다시 읽어도 같다
        self.assertFalse(t.is_api_version(md_briefing()))
        changed = api_briefing()
        changed["headline"] = ["손댄 줄"]
        self.assertFalse(t.is_api_version(changed))
        self.assertFalse(t.is_api_version({"date": TODAY}))


class StateTest(TickBase):
    def test_missing_state_is_empty(self):
        self.assertEqual(t.load_state(), {})

    def test_broken_state_fails_closed(self):
        t.STATE.write_text('{"2026-12-08": {"local": [', encoding="utf-8")
        with self.assertRaises(t.StateError):
            t.load_state()
        self.codes = [0]
        with self.assertRaises(t.StateError):
            self.step(8, 30)
        self.assertEqual(self.api_calls(), [])   # '아직 안 만듦'으로 보고 API 를 쓰지 않는다
        with self.assertRaises(t.StateError):
            t.x_step(self.at(8, 30))
        self.assertEqual(self.calls, [])

    def test_non_dict_state_fails_closed(self):
        t.STATE.write_text("[]", encoding="utf-8")
        with self.assertRaises(t.StateError):
            t.load_state()

    def test_save_is_atomic_and_prunes(self):
        t.save_state({"2026-11-01": {"x": {}}, TODAY: {"x": {"code": 0}}}, TODAY)
        self.assertEqual(json.loads(t.STATE.read_text(encoding="utf-8")), {TODAY: {"x": {"code": 0}}})
        self.assertFalse(t.STATE.with_name(t.STATE.name + ".tmp").exists())


class XStepTest(TickBase):
    def test_once_in_morning_and_neutral_log(self):
        line = t.x_step(self.at(8, 30))
        self.assertIn("종료 코드 0", line)
        self.assertNotIn("계정 이름", line)      # 화면 출력은 기록하지 않는다
        self.assertIsNone(t.x_step(self.at(8, 50)))
        self.assertIsNone(t.x_step(self.at(10, 30)))
        self.assertNotIn("--login", t.X_CODES[2])


class LockTest(TickBase):
    def test_second_process_skips(self):
        held = t.take_lock()
        self.assertIsNotNone(held)
        try:
            code = ("import sys; sys.path.insert(0, sys.argv[1]); import tick; from pathlib import Path; "
                    "tick.LOCK = Path(sys.argv[2]); print('none' if tick.take_lock() is None else 'got')")
            out = subprocess.run([sys.executable, "-X", "utf8", "-c", code, str(TOOLS), str(t.LOCK)],
                                 capture_output=True, text=True, encoding="utf-8", timeout=60)
            self.assertEqual(out.stdout.strip(), "none", out.stderr)
        finally:
            held.close()
        again = t.take_lock()
        self.assertIsNotNone(again)
        again.close()

    def test_main_skips_when_locked(self):
        real = t.take_lock
        t.take_lock = lambda: None
        try:
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                self.assertEqual(t.main(), 0)
        finally:
            t.take_lock = real
        self.assertIn("이번 시간은 건너뜀", buf.getvalue())
        self.assertEqual(self.calls, [])

    def test_collect_dispatch_has_short_timeout(self):
        t.feed_age_hours = lambda: 5.0
        real_step, real_x = t.briefing_step, t.x_step
        t.briefing_step = lambda now, deadline: "견본"
        t.x_step = lambda now: None
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                t.main()
        finally:
            t.briefing_step, t.x_step = real_step, real_x
        gh = [c for c in self.calls if c[0][0] == "gh"]
        self.assertEqual(len(gh), 1)
        self.assertLessEqual(gh[0][1], 120)


class RunOutputTest(unittest.TestCase):
    """run() 은 표준 출력과 표준 오류를 나온 차례대로 합친다(로그·한 줄 요약이 경고로 뒤바뀌지 않게)."""

    def test_stdout_and_stderr_in_order(self):
        code = ("import sys\nprint('하나')\nprint(' 경고: 둘', file=sys.stderr)\nprint('셋')\n"
                "print(' 경고: 넷', file=sys.stderr)\nprint('2026-12-08 브리핑 올림')\nsys.exit(3)")
        rc, out = t.run([sys.executable, "-X", "utf8", "-c", code], timeout=60)
        self.assertEqual(rc, 3)
        self.assertEqual(out.splitlines(), ["하나", " 경고: 둘", "셋", " 경고: 넷", "2026-12-08 브리핑 올림"])

    def test_summary_line_skips_warnings(self):
        self.assertEqual(t.summary_line(["결과: a", "2026-12-08 브리핑 올림", "경고: 늦게 찍힌 경고"]),
                         "2026-12-08 브리핑 올림")
        self.assertEqual(t.summary_line(["경고: 하나뿐"]), "경고: 하나뿐")
        self.assertEqual(t.summary_line([]), "")


class LocalSummaryTest(TickBase):
    def test_local_summary_not_replaced_by_warning(self):
        t.run = lambda args, timeout=1800: (0, (
            " 비용: 요청 1번 → 추정 $0.88\n 결과: 견본\n2026-12-08 브리핑 올림\n"
            " 경고: 릴리스 노트 받기 실패(sample-org/agent-cli v1.2.3): HTTPError HTTP Error 403 — 건너뜀"))
        code, line = t.local_briefing(TODAY, 1, 600)
        self.assertEqual(code, 0)
        self.assertTrue(line.startswith("2026-12-08 브리핑 올림"), line)
        self.assertIn("비용:", line)


class XFeedStepTest(TickBase):
    """앱용 X 피드 봉인·올리기 연동(봉인 CLI 는 가짜 run, 시험용 열쇠만)."""

    KEY = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8="   # 시험용(진짜 열쇠 아님)
    FEED = json.dumps({"generatedAt": "2026-12-08T08:30:00+09:00", "count": 1,
                       "items": [{"id": "1", "summary": "지어낸 견본 요약"}]}, ensure_ascii=False).encode("utf-8")

    def setUp(self):
        super().setUp()
        t.X_FEED_ENV.write_text(f"X_FEED_KEY={self.KEY}\n", encoding="utf-8")
        self.full = []            # 봉인 CLI 를 부른 전체 인자
        self.seal_out = (0, "X 피드 봉인해 올림(올린 기록 없음): 평문 1바이트 · 항목 1개 → x/feed.json")
        base_run = t.run

        def run(args, timeout=1800):
            names = [Path(str(a)).name for a in args]
            if "seal_x_feed.py" in names:
                self.calls.append((names, timeout))
                self.full.append(([str(a) for a in args], timeout))
                return self.seal_out
            if "x_collect.py" in names:
                t.X_FEED_SRC.write_bytes(self.FEED)      # 수집이 앱용 피드를 새로 쓴다
            return base_run(args, timeout)
        t.run = run

    def test_nothing_without_feed(self):
        self.assertIsNone(t.x_feed_step())
        self.assertEqual(self.calls, [])

    def test_new_feed_sealed_with_briefing_python(self):
        t.X_FEED_SRC.write_bytes(self.FEED)
        line = t.x_feed_step()
        self.assertEqual(line, "종료 코드 0: " + self.seal_out[1])
        self.assertEqual(len(self.full), 1)
        args, timeout = self.full[0]
        self.assertEqual(args[0], str(t.BRIEFING_PY))           # 시스템 파이썬(cryptography 없음)이 아니라
        self.assertEqual(Path(args[3]).name, "seal_x_feed.py")
        self.assertEqual(args[4:], ["--in", str(t.X_FEED_SRC), "--state", str(t.X_FEED_STATE)])
        self.assertLessEqual(timeout, 180)

    def test_already_uploaded_is_skipped(self):
        t.X_FEED_SRC.write_bytes(self.FEED)
        t.seal_x_feed.write_state(t.X_FEED_STATE, self.FEED, t.seal_x_feed.parse_key(self.KEY))
        self.assertIsNone(t.x_feed_step())
        self.assertEqual(self.calls, [])
        t.X_FEED_SRC.write_bytes(self.FEED + b" ")               # 바뀌면 다시 올린다
        self.assertIsNotNone(t.x_feed_step())
        self.assertEqual(len(self.full), 1)

    def test_missing_briefing_python_skips_with_line(self):
        t.X_FEED_SRC.write_bytes(self.FEED)
        t.BRIEFING_PY.unlink()
        line = t.x_feed_step()
        self.assertIn("브리핑 전용 파이썬이 없어 건너뜀", line)
        self.assertEqual(self.calls, [])

    def test_after_morning_collect_and_failure_does_not_stop_others(self):
        self.seal_out = (2, "실패(올리지 않음): 열쇠 X_FEED_KEY 가 없음(환경 변수나 저장소 .env 에 둔다)")
        t.feed_age_hours = lambda: 1.0
        real_step = t.briefing_step
        t.briefing_step = lambda now, deadline: "견본"
        buf = io.StringIO()
        try:
            with contextlib.redirect_stdout(buf):
                t.steps(self.at(8, 30), dt.datetime.now(KST) + dt.timedelta(minutes=50))
        finally:
            t.briefing_step = real_step
        names = [c[0] for c in self.calls]
        self.assertIn("x_collect.py", names[0])                              # X 수집이 먼저
        self.assertIn("seal_x_feed.py", names[1])                            # 바로 뒤에 봉인
        out = buf.getvalue()
        self.assertIn(" X 피드: 종료 코드 2: 실패(올리지 않음)", out)
        self.assertIn(" 브리핑: 견본", out)                                   # 다른 단계는 계속
        self.assertIn(" 설명:", out)

    def test_step_exception_does_not_stop_others(self):
        real_step, real_pending = t.briefing_step, t.seal_x_feed.pending
        t.briefing_step = lambda now, deadline: "견본"
        t.feed_age_hours = lambda: 1.0

        def broken(*a, **k):
            raise OSError("디스크")
        t.seal_x_feed.pending = broken
        buf = io.StringIO()
        try:
            with contextlib.redirect_stdout(buf):
                t.steps(self.at(10, 30), dt.datetime.now(KST) + dt.timedelta(minutes=50))
        finally:
            t.briefing_step, t.seal_x_feed.pending = real_step, real_pending
        out = buf.getvalue()
        self.assertIn(" X 피드 실패: OSError", out)
        self.assertIn(" 브리핑: 견본", out)


class ShadowStepTest(TickBase):
    """같은 소식 잇기 그림자 운행 단계: 수집 확인 뒤·설명 앞에서 돌고, 무엇이 잘못돼도 설명 단계를 막지 않는다."""

    def setUp(self):
        super().setUp()
        self.shadow = (0, "항목 150(기억 150) · 연결 3(주소 1·열쇠 1·번역 1)")
        base_run = t.run

        def run(args, timeout=1800):
            names = [Path(str(a)).name for a in args]
            if "links_shadow.py" in names:
                self.calls.append((names, timeout))
                if isinstance(self.shadow, Exception):
                    raise self.shadow
                return self.shadow
            return base_run(args, timeout)
        t.run = run
        t.feed_age_hours = lambda: 1.0
        self.real_step = t.briefing_step
        t.briefing_step = lambda now, deadline: "견본"

    def tearDown(self):
        t.briefing_step = self.real_step
        super().tearDown()

    def steps(self, minutes=50):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            t.steps(self.at(10, 30), dt.datetime.now(KST) + dt.timedelta(minutes=minutes))
        return buf.getvalue()

    def names(self):
        return [c[0] for c in self.calls]

    def test_runs_between_collect_and_explain_with_hard_timeout(self):
        out = self.steps()
        names = self.names()
        shadow = next(k for k, n in enumerate(names) if "links_shadow.py" in n)
        explain = next(k for k, n in enumerate(names) if "explain.py" in n)
        self.assertLess(shadow, explain)
        self.assertLessEqual(self.calls[shadow][1], 180)
        self.assertLess(out.index(" 수집:"), out.index(" 같은 소식(그림자): 항목 150"))
        self.assertLess(out.index(" 같은 소식(그림자):"), out.index(" 설명:"))

    def test_failure_or_timeout_does_not_stop_explain(self):
        for result, line in (((1, "Traceback\nValueError: 깨짐"), " 같은 소식(그림자): 종료 코드 1: ValueError: 깨짐"),
                             ((124, "links_shadow.py 시간 초과(180초)"), " 같은 소식(그림자): 종료 코드 124"),
                             (RuntimeError("터짐"), " 같은 소식(그림자) 실패: RuntimeError")):
            self.calls.clear()
            self.shadow = result
            out = self.steps()
            self.assertIn(line, out)
            self.assertTrue(any("explain.py" in n for n in self.names()), out)
            self.assertIn(" 설명:", out)

    def test_skipped_when_time_is_short(self):
        out = self.steps(minutes=6)
        self.assertIn(" 같은 소식(그림자): 이번 시간은 남은 시간이 모자라 건너뜀", out)
        self.assertFalse(any("links_shadow.py" in n for n in self.names()))
        self.assertTrue(any("explain.py" in n for n in self.names()))


if __name__ == "__main__":
    unittest.main()
