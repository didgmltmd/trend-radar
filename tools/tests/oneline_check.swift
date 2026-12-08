// 설명 한 줄(oneLine) 다듬기 확인. 'iOS 빌드 확인'(맥 러너)이 앱의 다듬기 코드(ios/Shared/OneLineText.swift)와 함께
// 컴파일해, 파이썬(tools/explain.py normalize_one_line)과 같은 견본 표를 앱 쪽 Clean.normalizedOneLine 으로 돌린다.
// 앱 소스에 섞이지 않게 여기 둔다.
//   xcrun --sdk macosx swiftc -parse-as-library ios/Shared/OneLineText.swift tools/tests/oneline_check.swift -o oneline_check
//   ./oneline_check tools/tests/fixtures/oneline-cases.json
// 견본 표 = [{"in": 입력, "out": 기대값}]. 기대값과 같은지, 두 번 걸어도 같은지(멱등) 본다. 하나라도 어긋나면 0이 아닌 코드로 끝난다.
import Foundation

/// 앱에서는 TextRules.swift 가 정의하는 이름 공간. OneLineText.swift 는 Foundation만 쓰는 extension Clean 이라
/// 여기서는 빈 이름 공간만 둔다(다른 Clean 기능은 이 확인에서 부르지 않는다).
enum Clean {}

@main
enum OneLineCheck {
    static func fail(_ message: String) -> Never {
        print("  FAIL ", message)
        exit(1)
    }

    static func main() {
        guard CommandLine.arguments.count == 2 else { fail("사용: oneline_check <견본 표 json 경로>") }
        let path = CommandLine.arguments[1]
        guard let raw = FileManager.default.contents(atPath: path) else { fail("견본 표를 읽지 못함: \(path)") }
        guard let rows = (try? JSONSerialization.jsonObject(with: raw)) as? [[String: Any]], !rows.isEmpty else {
            fail("견본 표가 비어 있지 않은 JSON 배열이 아님")
        }

        var failures = 0
        for (i, row) in rows.enumerated() {
            guard let input = row["in"] as? String, let expected = row["out"] as? String else {
                print("  FAIL ", "\(i)번 줄에 in·out 글이 없음")
                failures += 1
                continue
            }
            let got = Clean.normalizedOneLine(input)
            let again = Clean.normalizedOneLine(got)
            if got != expected {
                print("  FAIL ", "\(input.debugDescription) → \(got.debugDescription) (기대 \(expected.debugDescription))")
                failures += 1
            } else if again != got {
                print("  FAIL ", "멱등 아님: \(input.debugDescription) → \(got.debugDescription) → \(again.debugDescription)")
                failures += 1
            }
        }
        // 견본 표 밖의 멱등 확인(파이썬 시험 test_idempotent 와 같은 글)
        for s in ["모델이다이다", "도구예요예요", "아이다이다."] {
            let once = Clean.normalizedOneLine(s)
            if Clean.normalizedOneLine(once) != once {
                print("  FAIL ", "멱등 아님: \(s.debugDescription)")
                failures += 1
            }
        }
        print(failures == 0 ? "  ok    견본 \(rows.count)개 모두 같음(멱등 포함)" : "  실패 \(failures)개 / 견본 \(rows.count)개")
        exit(failures == 0 ? 0 : 1)
    }
}
