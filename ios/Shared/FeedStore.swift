import Foundation
import CryptoKit

/// 한 번에 받는 세 부분. 위젯은 필요한 것만 받는다(브리핑 위젯은 explain을 받지 않음).
enum FeedPart: String, Hashable, CaseIterable {
    case feed, briefing, explain
}

enum FeedStore {
    /// Info.plist의 FeedBaseURL. 공개 주소라 비밀값이 아니다.
    static var baseURL: URL {
        let raw = Bundle.main.object(forInfoDictionaryKey: "FeedBaseURL") as? String
        return URL(string: raw ?? "https://didgmltmd.github.io/trend-radar/")!
    }

    /// 옛 앱이 쓰던 캐시 파일 이름을 그대로 쓴다(새 필드는 모두 Optional이라 옛 파일도 읽힌다).
    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("snapshot-v2.json")
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 25
        return URLSession(configuration: c)
    }()

    static func cached() -> Snapshot? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? decoder.decode(Snapshot.self, from: data)
    }

    /// 세 부분을 모두 받는다.
    static func load() async -> Snapshot {
        await load(parts: Set(FeedPart.allCases), onProgress: nil)
    }

    /// 요청한 부분만 받고 나머지는 캐시를 쓴다. 부분마다 성공이면 새 값·실패 nil, 실패면 옛 값·실패 이유.
    /// 하나라도 성공하면 캐시에 쓴다. onProgress는 부분 하나가 끝날 때마다(첫 받기 단계 글용) 부른다.
    static func load(parts: Set<FeedPart> = Set(FeedPart.allCases),
                     onProgress: (@MainActor @Sendable (FeedPart) -> Void)? = nil) async -> Snapshot {
        async let feedResult: Fetched<Feed> = fetch("feed.json", part: .feed,
                                                    wanted: parts.contains(.feed), onProgress: onProgress)
        async let briefingResult: Fetched<Briefing> = fetch("briefing/latest.json", part: .briefing,
                                                            wanted: parts.contains(.briefing), onProgress: onProgress)
        async let explainResult: Fetched<ExplainStore> = fetch("explain.json", part: .explain,
                                                               wanted: parts.contains(.explain), onProgress: onProgress)
        let (f, b, e) = await (feedResult, briefingResult, explainResult)

        var snap = cached() ?? Snapshot.empty
        let now = Date()
        var anySuccess = false

        switch f {
        case .skipped:
            break
        case .ok(let feed):
            snap.feed = feed
            snap.feedFailure = nil
            snap.failed = false
            snap.feedFetchedAt = now
            anySuccess = true
        case .failed(let why):
            snap.feedFailure = why
            snap.failed = true
        }

        switch b {
        case .skipped:
            break
        case .ok(let briefing):
            snap.briefing = briefing
            snap.briefingFailure = nil
            anySuccess = true
        case .failed(let why):
            snap.briefingFailure = why
        }

        switch e {
        case .skipped:
            break
        case .ok(let explain):
            snap.explain = explain
            snap.explainFailure = nil
            anySuccess = true
        case .failed(let why):
            snap.explainFailure = why
        }

        if anySuccess {
            snap.fetchedAt = now
            if let data = try? encoder.encode(snap) {
                try? data.write(to: cacheURL, options: .atomic)
            }
        }
        return snap
    }

    // MARK: - 받기

    /// XFeedStore도 같은 받기·실패 분류를 쓰므로 이 파일 안에서 함께 쓴다.
    fileprivate enum Fetched<T> {
        case skipped
        case ok(T)
        case failed(LoadFailure)
    }

    private static func fetch<T: Decodable>(_ path: String, part: FeedPart, wanted: Bool,
                                            onProgress: (@MainActor @Sendable (FeedPart) -> Void)?) async -> Fetched<T> {
        guard wanted else { return .skipped }
        let result: Fetched<T> = await get(path)
        if let onProgress {
            await onProgress(part)
        }
        return result
    }

    private static func get<T: Decodable>(_ path: String) async -> Fetched<T> {
        await get(url: baseURL.appendingPathComponent(path))
    }

    /// 실패 분류: 연결 문제(offlineCodes) → offline, HTTP 404 → notFound, 그 밖 HTTP·전송 → server,
    /// 풀기(opening, X 소식의 봉인 풀기)·읽기 → decode
    fileprivate static func get<T: Decodable>(url: URL, opening: ((Data) throws -> Data)? = nil) async -> Fetched<T> {
        var req = URLRequest(url: url)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let response: (Data, URLResponse)
        do {
            response = try await session.data(for: req)
        } catch let error as URLError {
            return .failed(offlineCodes.contains(error.code) ? .offline : .server)
        } catch {
            return .failed(.server)
        }

        guard let http = response.1 as? HTTPURLResponse else { return .failed(.server) }
        if http.statusCode == 404 { return .failed(.notFound) }
        guard http.statusCode == 200 else { return .failed(.server) }
        do {
            let body = try opening?(response.0) ?? response.0
            let value = try decoder.decode(T.self, from: body)
            return .ok(value)
        } catch {
            return .failed(.decode)
        }
    }

    /// 연결 문제로 보는 오류(소식·브리핑·설명·X 소식, 위젯도 같음)
    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .dataNotAllowed,
    ]

    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()
}

// MARK: - X 소식

/// X 소식(x-feed.json). PC 쪽 도구가 AES-256-GCM으로 잠가 공개 주소(gh-pages x/feed.json)에 올리고, 앱이 열쇠로 푼다
/// (형식은 XFeedSeal). 주소는 빌드 설정 X_FEED_URL → Info.plist XFeedURL(기본값이 공개 주소),
/// 열쇠는 빌드 설정 X_FEED_KEY → Info.plist XFeedKey(공개 저장소라 비밀값으로만 넣는다)로 받는다.
/// 저장소에는 없지만 빌드된 앱 번들의 Info.plist에는 평문으로 들어가 앱 파일(.ipa)을 가진 사람은 꺼낼 수 있다.
/// 그래서 빌드는 내부 테스터 밖으로 나누지 않는다(열쇠가 새면 gh-pages 기록 속 지난 봉인본도 풀린다).
/// 둘 중 하나라도 없으면(시뮬레이터 빌드 확인 등) X 구간을 아예 보이지 않는다.
/// 받는 방식은 FeedStore와 같다: 성공하면 캐시(푼 것)에 쓰고, 실패하면 마지막으로 받은 것과 실패 이유를 돌려준다.
/// 풀지 못하면(열쇠가 다름·형식이 바뀜·변조) 읽기 실패(decode)와 같게 다룬다.
/// 서버는 하루 한 번 새로 모은다. 위젯은 X를 쓰지 않는다(위젯 Info.plist에는 키가 없어 늘 꺼짐).
enum XFeedStore {
    /// https 주소만 받는다. 펼쳐지지 않은 "$(X_FEED_URL)"이나 빈 값이면 nil.
    static let url: URL? = {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "XFeedURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty, let url = URL(string: raw), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }()

    /// 봉인을 푸는 열쇠. base64로 적은 32바이트가 아니면(빈 값·펼쳐지지 않은 "$(X_FEED_KEY)" 포함) nil.
    static let key: SymmetricKey? = XFeedSeal.key(from: Bundle.main.object(forInfoDictionaryKey: "XFeedKey") as? String)

    /// 주소와 열쇠가 모두 있을 때만 X 구간을 보인다.
    static var isEnabled: Bool { url != nil && key != nil }

    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("x-feed-v1.json")
    }

    /// 주소나 열쇠가 없는 빌드에서는 옛 캐시도 쓰지 않는다.
    static func cached() -> XSnapshot? {
        guard isEnabled, let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? decoder.decode(XSnapshot.self, from: data)
    }

    /// 받는다. 성공하면 새 값을 캐시에 쓰고, 실패하면 지금 보이는 것(current, 없으면 캐시)에 실패 이유만 붙여 돌려준다.
    /// 앱이 들고 있는 것을 넘기면 그사이 시스템이 캐시 폴더를 비웠어도 보던 목록이 사라지지 않는다.
    static func load(keeping current: XSnapshot? = nil) async -> XSnapshot {
        var snap = current ?? cached() ?? .empty
        guard let url, let key else { return snap }
        let result: FeedStore.Fetched<XFeed> = await FeedStore.get(url: url, opening: { sealed in
            try XFeedSeal.open(sealed, using: key)
        })
        switch result {
        case .skipped:
            break
        case .ok(let feed):
            snap.feed = feed
            snap.failure = nil
            snap.fetchedAt = Date()
            if let data = try? encoder.encode(snap) {
                try? data.write(to: cacheURL, options: .atomic)
            }
        case .failed(let why):
            snap.failure = why
        }
        return snap
    }

    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()
}
