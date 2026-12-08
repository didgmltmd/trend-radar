"""tools/explain.py 의 한 줄(oneLine) 다듬기 시험(네트워크·모델 없이, 지어낸 견본만).

    python -X utf8 -m unittest discover -s tools/tests -v

같은 입력·기대값 표(fixtures/oneline-cases.json)를 앱 쪽 Swift 다듬기(ios/Shared/OneLineText.swift 의
Clean.normalizedOneLine) 확인 tools/tests/oneline_check.swift 에도 쓴다('iOS 빌드 확인' 맥 러너가 돌린다).
"""

import json
import re
import sys
import unittest
from pathlib import Path

TOOLS = Path(__file__).resolve().parent.parent
SWIFT = TOOLS.parent / "ios" / "Shared" / "OneLineText.swift"
sys.path.insert(0, str(TOOLS))
import explain as ex  # noqa: E402

CASES = json.loads((Path(__file__).resolve().parent / "fixtures" / "oneline-cases.json").read_text(encoding="utf-8"))


class NormalizeOneLine(unittest.TestCase):
    def test_cases_table(self):
        for c in CASES:
            with self.subTest(text=c["in"]):
                self.assertEqual(ex.normalize_one_line(c["in"]), c["out"])

    def test_copula_endings_stripped(self):
        self.assertEqual(ex.normalize_one_line("코드를 검사하는 CLI 도구예요."), "코드를 검사하는 CLI 도구")
        self.assertEqual(ex.normalize_one_line("음성 인식 모델이에요"), "음성 인식 모델")
        self.assertEqual(ex.normalize_one_line("수학 학습 회고록입니다."), "수학 학습 회고록")
        self.assertEqual(ex.normalize_one_line("새 추론 엔진이다."), "새 추론 엔진")

    def test_verbs_untouched(self):
        for s in ("스타가 크게 늘었다", "여러 언어를 지원해요", "새 런타임을 만들었어요", "데이터가 추가되었습니다",
                  "비용을 줄입니다", "화면에 보이다", "검토하고 있어요"):
            with self.subTest(text=s):
                self.assertEqual(ex.normalize_one_line(s), s)

    def test_only_trailing_period_on_verb_sentence(self):
        self.assertEqual(ex.normalize_one_line("문제를 우연히 해결했어요."), "문제를 우연히 해결했어요")

    def test_idempotent(self):
        samples = [c["in"] for c in CASES] + ["모델이다이다", "도구예요예요", "아이다이다."]
        for s in samples:
            with self.subTest(text=s):
                once = ex.normalize_one_line(s)
                self.assertEqual(ex.normalize_one_line(once), once)

    def test_empty_and_non_string(self):
        self.assertEqual(ex.normalize_one_line(""), "")
        self.assertEqual(ex.normalize_one_line("   \n"), "")
        self.assertIsNone(ex.normalize_one_line(None))
        self.assertEqual(ex.normalize_one_line("예요"), "예요")
        self.assertEqual(ex.normalize_one_line("."), ".")

    def test_english_untouched(self):
        for s in ("A fast Rust tool.", "CLI for agents", "Version 1.2."):
            with self.subTest(text=s):
                self.assertEqual(ex.normalize_one_line(s), s)


class SameRulesAsApp(unittest.TestCase):
    """앱 쪽 Swift(OneLineText.swift)의 낱말 목록이 파이썬과 같은지(규칙 자체는 맥 러너가 견본 표로 확인)."""

    @staticmethod
    def swift_list(name):
        src = SWIFT.read_text(encoding="utf-8")
        m = re.search(r"static let " + name + r"\b[^=]*=\s*\[(.*?)\]", src, re.S)
        assert m, name
        body = "\n".join(line.split("//")[0] for line in m.group(1).splitlines())
        return re.findall(r'"([^"]*)"', body)

    def test_verb_stems_match(self):
        stems = self.swift_list("verbStems")
        self.assertEqual(len(stems), len(set(stems)), "Swift verbStems 에 겹친 낱말")
        self.assertEqual(set(stems), set(ex.VERB_STEMS))

    def test_copula_endings_match(self):
        self.assertEqual(tuple(self.swift_list("copulaEndings")), ex.COPULA_ENDINGS)

    def test_vowel_guard_endings_match(self):
        self.assertEqual(set(self.swift_list("vowelGuardedEndings")), set(ex.VOWEL_GUARDED_ENDINGS))


class NormalizeStore(unittest.TestCase):
    def test_cached_entries_fixed_without_model(self):
        store = {"version": 1, "items": {
            "github:a/b": {"oneLine": "터미널용 코딩 에이전트예요.", "what": "견본"},
            "hackernews:1": {"oneLine": "취약점이 공개됐어요", "what": "견본"},
            "papers:2": {"oneLine": "영상 생성 모델", "what": "견본"},
            "hf-models:c/d": {"oneLine": None, "what": "견본"},
        }}
        self.assertEqual(ex.normalize_store(store), 1)
        self.assertEqual(store["items"]["github:a/b"]["oneLine"], "터미널용 코딩 에이전트")
        self.assertEqual(store["items"]["hackernews:1"]["oneLine"], "취약점이 공개됐어요")
        self.assertIsNone(store["items"]["hf-models:c/d"]["oneLine"])
        self.assertEqual(ex.normalize_store(store), 0)  # 두 번째에는 바뀔 것이 없다

    def test_prompt_asks_for_noun_phrase(self):
        prompt = ex.PROMPT.format(title="t", url="u", signals="s", material="m")
        self.assertIn("명사로 끝", prompt)
        self.assertIn("좋은 예", prompt)
        self.assertIn("나쁜 예", prompt)


if __name__ == "__main__":
    unittest.main()
