import Foundation

// 설명 한 줄(oneLine) 다듬기. tools/explain.py 의 normalize_one_line 과 같은 규칙이다
// (같은 견본 표 tools/tests/fixtures/oneline-cases.json). 바꾸면 둘을 함께 바꾸고 견본 표에 넣는다.
// 서버가 이미 다듬어 올리지만, 예전 캐시·다듬기 전 데이터를 위해 앱도 한 번 더 건다.
// Foundation만 쓴다: 'iOS 빌드 확인'이 이 파일을 tools/tests/oneline_check.swift 와 함께 맥용으로 따로 컴파일해
// 견본 표를 돌린다(TextRules.swift 는 SwiftUI·UIKit 토큰에 묶여 따로 떼어 컴파일할 수 없다).
// 모르면 지우지 않는다: 낱말을 자르는 것보다 문장 꼴이 남는 편이 낫다.

extension Clean {
    /// 끝의 서술격 조사(이에요·예요·입니다·이다)와 한글 뒤 마침표 하나만 지운다.
    /// 동사("늘었다", "지원해요", "줄입니다", "선보입니다")와 영어는 그대로. 두 번 걸어도 결과가 같다(멱등).
    static func normalizedOneLine(_ s: String) -> String {
        let all = Array(s.unicodeScalars)
        let once = oneLinePass(all)
        // 한 번 더 다듬어지는 글(예: "…이다이다")은 어디까지 지울지 모르므로 앞뒤 공백만 지운다
        return scalarString(oneLinePass(once) == once ? once : trimSpaces(all))
    }

    private static let copulaEndings: [String] = ["이에요", "입니다", "이다", "예요"]

    /// 받침 없는 글자 뒤에서 지우지 않는 조사. '이'가 이름 끝일 수 있다: "게이트웨이에요"(게이트웨이+에요 오기),
    /// "게이트웨이다"(게이트웨이+다). 지우면 "게이트웨"가 되므로 남긴다("도구이다"처럼 바른 꼴도 남지만 자르는 것보다 낫다).
    /// '입니다'는 받침 없는 이름 뒤에 그대로 붙으므로("도구입니다") 넣지 않는다.
    private static let vowelGuardedEndings: Set<String> = ["이에요", "이다"]

    /// 'X이다'가 동사인 낱말. 끝 낱말이 이것이면 조사가 아니므로 지우지 않는다.
    /// '들'로 끝나는 낱말(들이다·곁들이다·물들이다·길들이다·받아들이다, 복수 '도구들')은 strippedCopula가 따로 막는다.
    private static let verbStems: Set<String> = [
        // 줄이다·높이다·보이다·먹이다·벌이다 …
        "줄", "높", "보", "먹", "죽", "붙", "녹", "늘", "속", "기울", "끓", "숙", "쌓", "놓", "쓰", "묶", "섞",
        "꺾", "덮", "엮", "깎", "닦", "볶", "움직", "모", "고", "아니", "벌", "졸", "삭", "썩", "꼬", "트", "끼", "쏘",
        "선보", "돋보", "엿보", "내보", "덧붙", "뒤섞",
        // 흉내말 + 이다(깜빡이다·반짝이다·끄덕이다·출렁이다 …)
        "깜빡", "깜박", "껌뻑", "끔뻑", "반짝", "번쩍", "번뜩", "번득", "끄덕", "끄떡", "까딱", "까닥", "꾸벅",
        "출렁", "일렁", "울렁", "철렁", "찰랑", "펄럭", "퍼덕", "파닥", "펄떡", "팔딱", "헐떡", "할딱", "허덕",
        "들썩", "들먹", "뒤척", "서성", "망설", "속삭", "글썽", "훌쩍", "끈적", "덜컹", "꿈쩍", "꿈적", "기웃",
        "갸웃", "뒤뚱", "지껄", "끼적", "끄적", "긁적",
    ]

    private static func isSpace(_ c: Unicode.Scalar) -> Bool { c.properties.isWhitespace }

    private static func isHangulSyllable(_ c: Unicode.Scalar) -> Bool { (0xAC00...0xD7A3).contains(c.value) }

    /// 받침 없는 한글 글자인지(가·도·이 …).
    private static func hasNoFinalConsonant(_ c: Unicode.Scalar) -> Bool {
        isHangulSyllable(c) && (c.value - 0xAC00) % 28 == 0
    }

    private static func scalarString<S: Sequence>(_ s: S) -> String where S.Element == Unicode.Scalar {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: s)
        return String(v)
    }

    private static func trimSpaces(_ s: [Unicode.Scalar]) -> [Unicode.Scalar] {
        var lo = 0
        var hi = s.count
        while lo < hi, isSpace(s[lo]) { lo += 1 }
        while hi > lo, isSpace(s[hi - 1]) { hi -= 1 }
        return Array(s[lo..<hi])
    }

    /// 끝의 서술격 조사 하나를 지운 글. 지울 것이 없거나 지우면 안 되면 nil.
    private static func strippedCopula(_ t: [Unicode.Scalar]) -> [Unicode.Scalar]? {
        for ending in copulaEndings {
            let suffix = Array(ending.unicodeScalars)
            guard t.count >= suffix.count, Array(t.suffix(suffix.count)) == suffix else { continue }
            let rest = Array(t.dropLast(suffix.count))
            // 조사가 낱말에 붙어 있지 않음
            guard let last = rest.last, !isSpace(last) else { return nil }
            if vowelGuardedEndings.contains(ending), hasNoFinalConsonant(last) { return nil }
            let lastWord = rest.split(whereSeparator: { isSpace($0) }).last.map { scalarString($0) } ?? ""
            if verbStems.contains(lastWord) || lastWord.hasSuffix("들") { return nil }
            return rest
        }
        return nil
    }

    private static func oneLinePass(_ s: [Unicode.Scalar]) -> [Unicode.Scalar] {
        var t = trimSpaces(s)
        if t.count >= 2, t[t.count - 1] == ".", t[t.count - 2] != ".", isHangulSyllable(t[t.count - 2]) {
            t = trimSpaces(Array(t.dropLast()))
        }
        return strippedCopula(t) ?? t
    }
}
