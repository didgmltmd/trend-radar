"""tools/links.py(번역 다리·글자 연결 스위치)와 tools/links_shadow.py(그림자 운행) 시험. 네트워크·Gemma 없이 가짜로.

    python -X utf8 -m unittest discover -s tools/tests -v

견본은 모두 지어낸 것이다([합성]). 번역 다리 문턱(21.17)은 실제 값 그대로 시험하려고, IDF 가 운영(기억 수백~천여 개)과
비슷한 크기가 되게 서로 겹치지 않는 채움 항목을 함께 넣는다.
"""

import contextlib
import csv
import datetime as dt
import io
import json
import os
import sys
import tempfile
import unittest
import urllib.error
from pathlib import Path

TOOLS = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOLS))
import links as L  # noqa: E402
import links_shadow as S  # noqa: E402

KST = dt.timezone(dt.timedelta(hours=9))
NOW = dt.datetime(2026, 12, 10, 16, 30, tzinfo=KST)
GEN = "2026-12-10T16:20:00+09:00"


def filler(n=300):
    """서로 낱말이 겹치지 않는 영어 항목(IDF 를 운영 규모로 맞추는 채움)."""
    return [{"id": f"hackernews:9{k:05d}", "source": "hackernews", "title": f"Zq{k}alpha Zq{k}beta Zq{k}gamma notes",
             "url": f"https://example.org/filler/{k}", "discussUrl": f"https://news.ycombinator.com/item?id=9{k:05d}",
             "createdAt": "2026-12-10T05:00:00Z"} for k in range(n)]


GN = {"id": "geeknews:5001", "source": "geeknews", "title": "Velorant 3.0 출시: 오픈소스 그래프 데이터베이스의 쿼리 엔진을 다시 작성",
      "url": "https://news.hada.io/topic?id=5001", "publishedAt": "2026-12-10T12:00+09:00"}
GN_EN = "Velorant 3.0 released: open-source graph database rewrites its query engine"
HN = {"id": "hackernews:7001", "source": "hackernews",
      "title": "Velorant 3.0: open-source graph database rewrites its query engine",
      "url": "https://velorant.example/blog/3-0", "discussUrl": "https://news.ycombinator.com/item?id=7001",
      "createdAt": "2026-12-10T01:00:00Z"}
LOB = {"id": "lobsters:https://velorant.example/blog/3-0-notes", "source": "lobsters",
       "title": "Velorant 3.0: open-source graph database rewrites its query engine",
       "url": "https://velorant.example/blog/3-0-notes", "publishedAt": "2026-12-10T11:00+09:00"}
# 주소 연결: 같은 글을 두 출처가 실음
ANN = {"id": "announcements:https://blog.example.com/post-1", "source": "announcements", "title": "Quillmark ships offline sync",
       "url": "https://blog.example.com/post-1?utm_source=rss", "publishedAt": "2026-12-10T09:00+09:00"}
HN2 = {"id": "hackernews:7002", "source": "hackernews", "title": "Quillmark ships offline sync",
       "url": "https://www.blog.example.com/post-1/", "discussUrl": "https://news.ycombinator.com/item?id=7002",
       "createdAt": "2026-12-10T02:00:00Z"}
# 열쇠 연결: 저장소
GH = {"id": "github:fernwood/tidepool", "source": "github", "title": "fernwood/tidepool",
      "url": "https://github.com/fernwood/tidepool", "firstSeen": "2026-12-10"}
HN3 = {"id": "hackernews:7003", "source": "hackernews", "title": "Show HN: Tidepool, a tiny job queue",
       "url": "https://github.com/fernwood/tidepool", "discussUrl": "https://news.ycombinator.com/item?id=7003",
       "createdAt": "2026-12-10T03:00:00Z"}
# 제목 글자만으로 잇던 한↔영(로마자 이름이 겹침): 그림자 설정에서는 잇지 않아야 한다
GN_X = {"id": "geeknews:5002", "source": "geeknews", "title": "Brindle Lattice Toolkit 2.4 공개",
        "url": "https://news.hada.io/topic?id=5002", "publishedAt": "2026-12-10T10:00+09:00"}
HN_X = {"id": "hackernews:7004", "source": "hackernews", "title": "Brindle Lattice Toolkit 2.4",
        "url": "https://brindle.example/2-4", "discussUrl": "https://news.ycombinator.com/item?id=7004",
        "createdAt": "2026-12-10T00:30:00Z"}


def feed_of(*items):
    """feed.json 모양(목록 여러 개 + 주제·출처 목록)."""
    return {"version": 1, "generatedAt": GEN, "sources": [{"id": "hackernews", "ok": True, "count": 1}],
            "topics": [{"id": "agents", "label": "에이전트"}],
            "hackernews": [x for x in items if x["source"] == "hackernews"],
            "github": [x for x in items if x["source"] == "github"],
            "fresh": [x for x in items if x["source"] not in ("hackernews", "github")]}


class FakeGemma:
    """links_shadow.Gemma 에 끼우는 가짜 post. answers: 한국어 제목 → 영어 답(없으면 '?'), script: 앞에서부터 쓸 상태 목록."""

    def __init__(self, answers, script=()):
        self.answers, self.script, self.prompts = dict(answers), list(script), []

    def __call__(self, prompt, timeout):
        self.prompts.append(prompt)
        if self.script:
            st = self.script.pop(0)
            if st != 200:
                raise urllib.error.HTTPError("http://x", st, "x", {}, None)
        src = prompt.rsplit("Korean headline: ", 1)[1].split("\n", 1)[0]
        return self.answers.get(src, "?")


def gemma(post, deadline=1e12, clock=None):
    clock = clock or (lambda: 0.0)
    return S.Gemma("http://gemma.invalid/v1", "k", "m", deadline, post=post, sleep=lambda s: None, clock=clock)


class LinksBridgeTest(unittest.TestCase):
    def items(self):
        return filler() + [GN, HN, LOB, GN_X, HN_X]

    def edges(self, res):
        return {(tuple(sorted((res.ids[i], res.ids[j]))), k) for i, j, k, _ in res.edges}

    def test_needs_translation(self):
        self.assertTrue(L.needs_translation(GN))
        self.assertFalse(L.needs_translation(HN))
        self.assertFalse(L.needs_translation({**GN, "source": "lobsters"}))   # 모델 입력 금지 출처

    def test_bridge_links_translated_item_across_sources(self):
        res = L.link_items(self.items(), L.SHADOW_CONFIG, translations={GN["id"]: GN_EN})
        bridge = [(res.ids[i], res.ids[j], s) for i, j, k, s in res.edges if k == "bridge"]
        self.assertEqual([tuple(sorted(b[:2])) for b in bridge], [tuple(sorted((GN["id"], HN["id"])))])
        self.assertGreaterEqual(bridge[0][2], L.DEFAULT_CONFIG.bridge_thr)
        # Lobsters(모델 입력 금지)는 번역 다리에 끼지 않는다
        self.assertNotIn(LOB["id"], {x for b in bridge for x in b[:2]})

    def test_bridge_respects_threshold_window_and_source(self):
        far = {**HN, "createdAt": "2026-12-04T01:00:00Z"}                  # 5일 넘게 떨어짐(창 96시간 밖)
        res = L.link_items(filler() + [GN, far], L.SHADOW_CONFIG, translations={GN["id"]: GN_EN})
        self.assertFalse([e for e in res.edges if e[2] == "bridge"])
        same_src = {**HN, "id": "geeknews:5009", "source": "geeknews"}       # 같은 출처끼리는 잇지 않는다
        res = L.link_items(filler() + [GN, same_src], L.SHADOW_CONFIG, translations={GN["id"]: GN_EN})
        self.assertFalse([e for e in res.edges if e[2] == "bridge"])
        weak = {**HN, "title": "Velorant release notes"}                      # 겹치는 낱말이 적으면 문턱 아래
        res = L.link_items(filler() + [GN, weak], L.SHADOW_CONFIG, translations={GN["id"]: GN_EN})
        self.assertFalse([e for e in res.edges if e[2] == "bridge"])

    def test_shadow_config_turns_off_title_only_links(self):
        items = self.items()
        default = self.edges(L.link_items(items))
        pair_x = tuple(sorted((GN["id"], HN["id"])))       # 한글이 많은 제목: 문자 체계가 다른 제목끼리('title-x')
        pair_t = tuple(sorted((GN_X["id"], HN_X["id"])))   # 한글이 조금뿐인 제목: 같은 문자 체계로 친다('title')
        self.assertIn((pair_x, "title-x"), default)        # 기본 설정은 제목 글자만으로 잇는다
        self.assertIn((pair_t, "title"), default)
        shadow = self.edges(L.link_items(items, L.SHADOW_CONFIG))
        self.assertFalse({k for _, k in shadow} & {"title", "title-x"})
        self.assertFalse({pair_x, pair_t} & {p for p, _ in shadow})

    def test_without_translations_default_is_unchanged(self):
        items = self.items()
        a = L.link_items(items)
        b = L.link_items(items, translations={})
        self.assertEqual(a.edges, b.edges)
        self.assertFalse([e for e in a.edges if e[2] == "bridge"])

    def test_keys_still_link_under_shadow_config(self):
        res = L.link_items(filler(50) + [ANN, HN2, GH, HN3], L.SHADOW_CONFIG)
        kinds = {k for p, k in self.edges(res)}
        self.assertIn("url", kinds)
        self.assertIn("repo", kinds)

    def test_build_links_records_bridge_method(self):
        out = L.build_links(self.items(), cfg=L.SHADOW_CONFIG, translations={GN["id"]: GN_EN}, generated_at=GEN)
        self.assertEqual(out["method"]["textKinds"], [])
        self.assertEqual(out["method"]["thresholds"]["bridge"], 21.17)
        story = next(s for s in out["stories"] if GN["id"] in {m["id"] for m in s["members"]})
        self.assertEqual(story["via"], ["bridge"])
        self.assertTrue(all("score" in m for m in story["members"]))


class ShadowRunTest(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.saved_env = os.environ.get("LINKS_SHADOW")
        os.environ["LINKS_SHADOW"] = "on"      # 저장소 .env 의 스위치 값과 무관하게 시험한다

    def tearDown(self):
        if self.saved_env is None:
            os.environ.pop("LINKS_SHADOW", None)
        else:
            os.environ["LINKS_SHADOW"] = self.saved_env

    def feed(self):
        return feed_of(*(filler(200) + [GN, HN, ANN, HN2, GH, HN3]))

    def run_once(self, g, now=NOW, feed=None):
        return S.run_once(self.dir, feed=feed or self.feed(), gemma=g, now=now)

    def rows(self):
        with open(self.dir / S.PAIRS_NAME, encoding="utf-8-sig", newline="") as f:
            return list(csv.DictReader(f))

    def test_first_run_writes_everything_locally(self):
        post = FakeGemma({GN["title"]: GN_EN})
        rec, line = self.run_once(gemma(post))
        self.assertEqual(rec["status"], "ok", rec["errors"])
        self.assertEqual(rec["byKind"], {"주소": 1, "열쇠": 1, "번역": 1})
        self.assertEqual((rec["gemmaCalls"], rec["newTranslations"], rec["translatedItems"]), (1, 1, 1))
        self.assertEqual(rec["newPairs"], 3)
        self.assertEqual(sorted(p.name for p in self.dir.iterdir()),
                         sorted([L.LINKS_NAME, L.MEMORY_NAME, S.CACHE_NAME, S.RUNS_NAME, S.PAIRS_NAME, S.STATE_NAME]))
        rows = self.rows()
        self.assertEqual(list(rows[0].keys()), list(S.PAIR_FIELDS))
        br = next(r for r in rows if r["종류"] == "번역")
        self.assertEqual({br["제목A"], br["제목B"]}, {GN["title"], HN["title"]})
        self.assertEqual(br["옮긴 제목"], GN_EN)
        self.assertEqual(br["판정"], "")
        self.assertEqual({r["종류"] for r in rows}, {"주소", "열쇠", "번역"})
        runs = [json.loads(x) for x in (self.dir / S.RUNS_NAME).read_text(encoding="utf-8").splitlines()]
        self.assertEqual(len(runs), 1)
        for k in ("at", "feedItems", "links", "byKind", "gemmaCalls", "seconds", "errors"):
            self.assertIn(k, runs[0])
        links = json.loads((self.dir / L.LINKS_NAME).read_text(encoding="utf-8"))
        self.assertEqual(len(links["stories"]), 3)
        self.assertIn("번역 1", line)
        self.assertNotIn("gemma.invalid", line + json.dumps(runs[0], ensure_ascii=False))   # 주소를 찍지 않는다

    def test_second_run_reuses_cache_and_only_new_pairs(self):
        self.run_once(gemma(FakeGemma({GN["title"]: GN_EN})))
        post = FakeGemma({})
        rec, _ = self.run_once(gemma(post), now=NOW + dt.timedelta(hours=1))
        self.assertEqual(post.prompts, [])                       # 같은 제목은 다시 묻지 않는다
        self.assertEqual((rec["byKind"]["번역"], rec["newPairs"], rec["judgePairsTotal"]), (1, 0, 3))
        self.assertEqual(len(self.rows()), 3)

    def test_rate_limit_pauses_then_retries(self):
        slept = []
        post = FakeGemma({GN["title"]: GN_EN}, script=[429, 200])
        g = S.Gemma("http://gemma.invalid/v1", "k", "m", 1e12, post=post, sleep=slept.append, clock=lambda: 0.0)
        rec, _ = self.run_once(g)
        self.assertEqual(rec["gemmaCalls"], 2)
        self.assertEqual(rec["byKind"]["번역"], 1)
        self.assertTrue(slept and slept[0] > 0)
        self.assertIn("HTTP 429×1", " ".join(rec["errors"]))

    def test_server_down_still_writes_key_links(self):
        more = [{**GN, "id": f"geeknews:60{k}", "title": f"한국어 제목 견본 {k}번", "url": f"https://news.hada.io/topic?id=60{k}"}
                for k in range(5)]
        post = FakeGemma({}, script=[503] * 50)
        rec, _ = self.run_once(gemma(post), feed=feed_of(*(filler(200) + [GN, HN, ANN, HN2, GH, HN3] + more)))
        self.assertEqual(rec["status"], "ok")
        # 연달아 실패하면 이번 회차는 더 묻지 않는다(동시 2개라 이미 나간 요청 하나는 더 셀 수 있다)
        self.assertIn(rec["gemmaCalls"], (S.DOWN_AFTER, S.DOWN_AFTER + 1))
        self.assertEqual(rec["byKind"], {"주소": 1, "열쇠": 1, "번역": 0})
        self.assertTrue(any("중단" in e for e in rec["errors"]))
        self.assertIn("HTTP 503×", " ".join(rec["errors"]))
        self.assertFalse((self.dir / S.CACHE_NAME).read_text(encoding="utf-8").strip())   # 실패는 캐시에 넣지 않는다

    def test_auth_error_stops_asking(self):
        post = FakeGemma({}, script=[401] * 5)
        rec, _ = self.run_once(gemma(post))
        self.assertEqual(rec["gemmaCalls"], 1)

    def test_deadline_passed_asks_nothing(self):
        post = FakeGemma({GN["title"]: GN_EN})
        rec, _ = self.run_once(gemma(post, deadline=0.0, clock=lambda: 10.0))
        self.assertEqual((post.prompts, rec["gemmaCalls"], rec["byKind"]["번역"]), ([], 0, 0))

    def test_retry_prompt_when_hangul_left(self):
        post = FakeGemma({GN["title"]: "Velorant 3.0 출시"})
        answers = iter(["Velorant 3.0 출시 released", GN_EN])
        g = gemma(lambda p, timeout: (post.prompts.append(p), next(answers))[1])
        rec, _ = self.run_once(g)
        self.assertEqual(rec["gemmaCalls"], 2)
        self.assertIn("previous attempt", post.prompts[1])
        cache = [json.loads(x) for x in (self.dir / S.CACHE_NAME).read_text(encoding="utf-8").splitlines()]
        self.assertEqual((cache[0]["out"], cache[0]["prompt"]), (GN_EN, "ko2en:v2-retry"))

    def test_no_gemma_keeps_key_links(self):
        rec, _ = self.run_once(None)
        self.assertEqual(rec["byKind"], {"주소": 1, "열쇠": 1, "번역": 0})
        self.assertEqual(rec["gemmaCalls"], 0)

    def test_stops_after_seven_days(self):
        self.run_once(None)
        rec, line = self.run_once(None, now=NOW + dt.timedelta(days=7, minutes=1))
        self.assertIsNone(rec)
        self.assertIn("끝남", line)
        runs = (self.dir / S.RUNS_NAME).read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(runs), 1)                             # 끝난 뒤에는 기록하지 않는다

    def test_switch_off(self):
        os.environ["LINKS_SHADOW"] = "off"
        rec, line = self.run_once(None)
        self.assertIsNone(rec)
        self.assertIn("off", line)
        self.assertFalse((self.dir / S.RUNS_NAME).exists())

    def test_broken_memory_is_not_overwritten(self):
        (self.dir / L.MEMORY_NAME).write_text("{깨짐", encoding="utf-8")
        rec, line = self.run_once(None)
        self.assertEqual(rec["status"], "error")
        self.assertEqual((self.dir / L.MEMORY_NAME).read_text(encoding="utf-8"), "{깨짐")
        self.assertIn("실패", line)

    def test_broken_cache_line_is_skipped(self):
        self.run_once(gemma(FakeGemma({GN["title"]: GN_EN})))
        with open(self.dir / S.CACHE_NAME, "a", encoding="utf-8") as f:
            f.write('{"key": "끊긴 줄')
        post = FakeGemma({})
        rec, _ = self.run_once(gemma(post), now=NOW + dt.timedelta(hours=1))
        self.assertEqual((post.prompts, rec["byKind"]["번역"]), ([], 1))

    def test_report_counts_judgments(self):
        self.run_once(gemma(FakeGemma({GN["title"]: GN_EN})))
        rows = self.rows()
        for r in rows:
            r["판정"] = "0" if r["종류"] == "번역" else "1"
        with open(self.dir / S.PAIRS_NAME, "w", encoding="utf-8-sig", newline="") as f:
            w = csv.DictWriter(f, fieldnames=S.PAIR_FIELDS)
            w.writeheader()
            w.writerows(rows)
        text = S.report(self.dir)
        self.assertIn("전체 | 3 | 3 | 2 | 1 | 0.333 |", text)
        self.assertIn("번역 | 1 | 1 | 0 | 1 | 1.000 |", text)
        self.assertIn("회차 1(실패 0", text)
        self.assertAlmostEqual(S.wilson_low(150, 150), 0.975, places=3)

    def test_main_with_feed_file_and_no_gemma(self):
        path = self.dir / "feed.json"
        path.write_text(json.dumps(self.feed(), ensure_ascii=False), encoding="utf-8")
        out = self.dir / "out"
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(S.main(["--feed", str(path), "--out", str(out), "--no-gemma"]), 0)
        self.assertTrue((out / L.LINKS_NAME).exists())
        self.assertIn("연결 2(주소 1·열쇠 1·번역 0)", buf.getvalue())


if __name__ == "__main__":
    unittest.main()
