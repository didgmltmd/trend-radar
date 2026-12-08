// X 피드 봉인 형식 확인. 'iOS 빌드 확인'(맥 러너)이 앱의 풀기 코드(ios/Shared/XFeedSeal.swift)와 함께 컴파일해,
// PC 쪽 파이썬 봉인 코드가 만든 시험 벡터를 진짜 CryptoKit으로 풀어 본다. 앱 소스에 섞이지 않게 여기 둔다.
//   xcrun --sdk macosx swiftc -parse-as-library ios/Shared/XFeedSeal.swift tools/tests/seal_check.swift -o seal_check
//   ./seal_check tools/tests/fixtures/x-feed-seal-vector.json
// 벡터 = {"keyB64": 시험용 고정 열쇠(진짜 열쇠 아님), "aad", "plaintext": 작은 가짜 XFeed JSON 글, "sealed": 공개 파일 모양}.
// 하나라도 어긋나면 0이 아닌 코드로 끝난다. 열쇠 값은 찍지 않는다.
import Foundation
import CryptoKit

/// 결과를 찍고 실패 수를 센다
final class Tally {
    private(set) var failures = 0

    func check(_ ok: Bool, _ label: String) {
        print(ok ? "  ok   " : "  FAIL ", label)
        if !ok { failures += 1 }
    }
}

@main
enum SealCheck {

    /// 던지면 이유 이름, 풀리면 nil
    static func openError(_ file: Data, _ key: SymmetricKey) -> String? {
        do {
            _ = try XFeedSeal.open(file, using: key)
            return nil
        } catch {
            return "\(error)"
        }
    }

    static func json(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    static func fail(_ message: String) -> Never {
        print("  FAIL ", message)
        exit(1)
    }

    static func main() {
        let tally = Tally()
        let check = tally.check
        guard CommandLine.arguments.count == 2 else { fail("사용: seal_check <시험 벡터 json 경로>") }
        let path = CommandLine.arguments[1]
        guard let raw = FileManager.default.contents(atPath: path) else { fail("시험 벡터를 읽지 못함: \(path)") }
        guard let vector = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else {
            fail("시험 벡터가 JSON 객체가 아님")
        }
        guard let keyB64 = vector["keyB64"] as? String, let aad = vector["aad"] as? String,
              let plaintext = vector["plaintext"] as? String, let sealed = vector["sealed"] as? [String: Any] else {
            fail("시험 벡터에 keyB64·aad·plaintext·sealed 중 빠진 것이 있음")
        }

        print("== 계약 상수")
        check(aad == "trend-radar/x-feed/v1", "벡터 aad = 계약 글")
        check(Data(aad.utf8) == XFeedSeal.aad, "앱 AAD = 벡터 aad")
        check(Set(sealed.keys) == ["v", "alg", "data"], "공개 파일 칸은 v·alg·data 셋뿐: \(sealed.keys.sorted())")
        check((sealed["v"] as? Int) == XFeedSeal.version, "v = \(XFeedSeal.version)")
        check((sealed["alg"] as? String) == XFeedSeal.algorithm, "alg = \(XFeedSeal.algorithm)")

        print("== 열쇠 읽기")
        guard let key = XFeedSeal.key(from: keyB64) else { fail("벡터 열쇠를 32바이트 열쇠로 읽지 못함") }
        check(key.bitCount == 256, "열쇠 256비트")
        check(XFeedSeal.key(from: " \n" + keyB64 + "\r\n\t") != nil, "앞뒤 공백·줄바꿈은 잘라서 읽음")
        check(XFeedSeal.key(from: Data(count: 16).base64EncodedString()) == nil, "16바이트 열쇠는 거절")
        check(XFeedSeal.key(from: Data(count: 33).base64EncodedString()) == nil, "33바이트 열쇠는 거절")
        check(XFeedSeal.key(from: "") == nil, "빈 열쇠는 거절")
        check(XFeedSeal.key(from: nil) == nil, "열쇠 없음은 거절")
        check(XFeedSeal.key(from: "$(X_FEED_KEY)") == nil, "펼쳐지지 않은 빌드 설정은 거절")

        print("== 파이썬이 봉인한 것 풀기")
        let file = json(sealed)
        let expected = Data(plaintext.utf8)
        guard let dataB64 = sealed["data"] as? String, let combined = Data(base64Encoded: dataB64) else {
            fail("sealed.data가 표준 base64가 아님")
        }
        check(combined.count == XFeedSeal.nonceByteCount + expected.count + XFeedSeal.tagByteCount,
              "data 길이 = nonce 12 + 평문 \(expected.count) + 태그 16 (실제 \(combined.count))")
        do {
            let opened = try XFeedSeal.open(file, using: key)
            check(opened == expected, "푼 바이트 = 벡터 plaintext의 UTF-8 바이트")
        } catch {
            check(false, "풀기 실패: \(error)")
        }
        let feed = (try? JSONSerialization.jsonObject(with: expected)) as? [String: Any]
        let items = feed?["items"] as? [[String: Any]]
        check(items != nil, "평문이 XFeed 모양(items 배열)")
        check(items?.allSatisfy { $0["id"] is String } ?? false, "글마다 id(앱이 꼭 읽는 칸)가 글자")

        print("== 한 바이트라도 바뀌면 풀리지 않음")
        let spots: [(String, Int)] = [
            ("nonce 첫 바이트", 0),
            ("nonce 끝 바이트", XFeedSeal.nonceByteCount - 1),
            ("암호문 첫 바이트", XFeedSeal.nonceByteCount),
            ("암호문 끝 바이트", combined.count - XFeedSeal.tagByteCount - 1),
            ("태그 첫 바이트", combined.count - XFeedSeal.tagByteCount),
            ("태그 끝 바이트", combined.count - 1),
        ]
        for (label, index) in spots where index >= 0 && index < combined.count {
            var bad = combined
            bad[bad.startIndex + index] ^= 0x01
            var envelope = sealed
            envelope["data"] = bad.base64EncodedString()
            let why = openError(json(envelope), key)
            check(why != nil, "\(label)를 바꾸면 실패(\(why ?? "풀림"))")
        }
        var otherKeyBytes = key.withUnsafeBytes { Data($0) }
        otherKeyBytes[otherKeyBytes.startIndex] ^= 0x01
        check(openError(file, SymmetricKey(data: otherKeyBytes)) != nil, "열쇠가 한 비트 다르면 실패")
        if let box = try? AES.GCM.SealedBox(combined: combined) {
            check((try? AES.GCM.open(box, using: key, authenticating: Data("trend-radar/x-feed/v2".utf8))) == nil,
                  "AAD가 다르면 실패")
            check((try? AES.GCM.open(box, using: key)) == nil, "AAD 없이 열면 실패(봉인할 때 AAD를 썼음)")
        } else {
            check(false, "data를 SealedBox(combined:)로 읽지 못함")
        }

        print("== 겉봉이 계약과 다르면 풀지 않음")
        var v2 = sealed
        v2["v"] = 2
        check(openError(json(v2), key) != nil, "v = 2는 거절")
        var otherAlg = sealed
        otherAlg["alg"] = "A128GCM"
        check(openError(json(otherAlg), key) != nil, "alg = A128GCM은 거절")
        var notBase64 = sealed
        notBase64["data"] = "!!" + dataB64
        check(openError(json(notBase64), key) != nil, "base64가 아닌 data는 거절")
        var short = sealed
        short["data"] = combined.prefix(XFeedSeal.nonceByteCount + XFeedSeal.tagByteCount - 1).base64EncodedString()
        check(openError(json(short), key) != nil, "27바이트 data는 거절")
        check(openError(expected, key) != nil, "봉인되지 않은 x-feed.json은 거절")
        check(openError(Data("not json".utf8), key) != nil, "JSON이 아니면 거절")

        print("== 같은 형식으로 봉인 → 풀기(CryptoKit combined 모양 확인)")
        do {
            let box = try AES.GCM.seal(expected, using: key, nonce: AES.GCM.Nonce(), authenticating: XFeedSeal.aad)
            guard let mine = box.combined else { fail("CryptoKit combined가 nil") }
            check(mine.count == combined.count, "CryptoKit combined 길이 = 파이썬 data 길이")
            let envelope: [String: Any] = ["v": 1, "alg": "A256GCM", "data": mine.base64EncodedString()]
            check((try? XFeedSeal.open(json(envelope), using: key)) == expected, "CryptoKit 봉인을 앱 코드로 풂")
        } catch {
            check(false, "CryptoKit 봉인 실패: \(error)")
        }

        print(tally.failures == 0 ? "모두 통과" : "실패 \(tally.failures)개")
        exit(tally.failures == 0 ? 0 : 1)
    }
}
