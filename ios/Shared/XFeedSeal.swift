import Foundation
import CryptoKit

/// X 소식 봉인 형식 v1. PC 쪽 도구가 x-feed.json을 AES-256-GCM으로 잠가 공개 주소(gh-pages x/feed.json)에 올리고,
/// 앱만 빌드 때 넣은 열쇠(빌드 설정 X_FEED_KEY → Info.plist XFeedKey)로 푼다. PC 쪽 봉인 코드와 반드시 같아야 한다:
///   파일 = {"v":1,"alg":"A256GCM","data":"<표준 base64(패딩 포함): nonce 12바이트 ‖ 암호문 ‖ 태그 16바이트>"}
///   AAD = ASCII "trend-radar/x-feed/v1", 열쇠 = base64로 적은 32바이트, 평문 = x-feed.json의 UTF-8 바이트 그대로
/// data는 CryptoKit의 combined 모양(AES.GCM.SealedBox(combined:))과 같다.
/// 'iOS 빌드 확인'이 이 파일을 tools/tests/seal_check.swift와 함께 맥에서 컴파일해 파이썬이 만든 시험 벡터를 풀어 보므로
/// Foundation·CryptoKit 말고는 쓰지 않는다.
enum XFeedSeal {
    static let version = 1
    static let algorithm = "A256GCM"
    static let aad = Data("trend-radar/x-feed/v1".utf8)

    static let keyByteCount = 32
    static let nonceByteCount = 12
    static let tagByteCount = 16

    /// 풀지 못한 이유(앱은 모두 '읽지 못함'으로 보이고, 확인 프로그램은 이름을 찍는다)
    enum OpenError: Error {
        case envelope, version, algorithm, base64, tooShort, sealedBox, authentication
    }

    /// 열쇠 글(base64) → 열쇠. 앞뒤 공백·줄바꿈은 자르고, 풀리지 않거나 정확히 32바이트가 아니면 nil.
    /// 펼쳐지지 않은 "$(X_FEED_KEY)"나 빈 값도 nil.
    static func key(from text: String?) -> SymmetricKey? {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let bytes = Data(base64Encoded: raw), bytes.count == keyByteCount else { return nil }
        return SymmetricKey(data: bytes)
    }

    /// 받은 파일의 겉봉. 계약에 없는 칸이 있어도 읽기는 하지만 쓰지 않는다.
    private struct Envelope: Decodable {
        var v: Int
        var alg: String
        var data: String
    }

    /// 받은 파일 → 평문(x-feed.json 바이트). 겉봉·판·알고리즘·base64·길이·인증 중 하나라도 맞지 않으면 던진다.
    static func open(_ file: Data, using key: SymmetricKey) throws -> Data {
        let envelope: Envelope
        do {
            envelope = try JSONDecoder().decode(Envelope.self, from: file)
        } catch {
            throw OpenError.envelope
        }
        guard envelope.v == version else { throw OpenError.version }
        guard envelope.alg == algorithm else { throw OpenError.algorithm }
        guard let combined = Data(base64Encoded: envelope.data) else { throw OpenError.base64 }
        guard combined.count >= nonceByteCount + tagByteCount else { throw OpenError.tooShort }

        let box: AES.GCM.SealedBox
        do {
            box = try AES.GCM.SealedBox(combined: combined)
        } catch {
            throw OpenError.sealedBox
        }
        do {
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw OpenError.authentication
        }
    }
}
