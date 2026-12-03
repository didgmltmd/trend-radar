import Foundation

enum FeedStore {
    /// Info.plist의 FeedBaseURL. 공개 주소라 비밀값이 아니다.
    static var baseURL: URL {
        let raw = Bundle.main.object(forInfoDictionaryKey: "FeedBaseURL") as? String
        return URL(string: raw ?? "https://didgmltmd.github.io/trend-radar/")!
    }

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

    /// 두 파일을 함께 받는다. 하나만 받아지면 받은 것만 바꾸고 나머지는 지난 값을 쓴다.
    static func load() async -> Snapshot {
        async let feed: Feed? = get("feed.json")
        async let briefing: Briefing? = get("briefing/latest.json")
        async let explain: ExplainStore? = get("explain.json")
        let (f, b, e) = await (feed, briefing, explain)
        let old = cached()
        if f == nil && b == nil {
            var s = old ?? .empty
            s.failed = true
            return s
        }
        let snap = Snapshot(feed: f ?? old?.feed, briefing: b ?? old?.briefing, explain: e ?? old?.explain,
                            fetchedAt: Date(), failed: f == nil)
        if let data = try? encoder.encode(snap) {
            try? data.write(to: cacheURL, options: .atomic)
        }
        return snap
    }

    private static func get<T: Decodable>(_ path: String) async -> T? {
        let url = baseURL.appendingPathComponent(path)
        var req = URLRequest(url: url)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        guard let result = try? await session.data(for: req),
              let http = result.1 as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        return try? decoder.decode(T.self, from: result.0)
    }

    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()
}

// MARK: - 화면에 쓰는 작은 도구

enum SourceStyle {
    static func label(_ source: String) -> String {
        switch source {
        case "github": return "GitHub"
        case "hackernews": return "Hacker News"
        case "hf-models": return "HF 모델"
        case "papers": return "논문"
        case "releases": return "릴리스"
        case "geeknews": return "GeekNews"
        case "lobsters": return "Lobsters"
        case "producthunt": return "Product Hunt"
        case "announcements": return "공식 발표"
        default: return source
        }
    }

    static func symbol(_ source: String) -> String {
        switch source {
        case "github": return "chevron.left.forwardslash.chevron.right"
        case "hackernews": return "flame.fill"
        case "hf-models": return "cube.fill"
        case "papers": return "doc.text.fill"
        case "releases": return "shippingbox.fill"
        case "geeknews": return "newspaper.fill"
        case "lobsters": return "bubble.left.and.bubble.right.fill"
        case "producthunt": return "sparkles"
        case "announcements": return "megaphone.fill"
        default: return "circle.fill"
        }
    }
}

enum TimeText {
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        if let d = iso.date(from: s) { return d }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }

    /// "오전 9:12" 또는 "어제 오후 6:00"처럼 짧게
    static func short(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        let cal = Calendar.current
        if cal.isDateInToday(d) {
            f.dateFormat = "a h:mm"
        } else if cal.isDateInYesterday(d) {
            f.dateFormat = "'어제' a h:mm"
        } else {
            f.dateFormat = "M월 d일 a h:mm"
        }
        return f.string(from: d)
    }

    static func relative(_ s: String?) -> String {
        guard let d = date(s) else { return "" }
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }
}

enum DeepLink {
    static let scheme = "trendradar"

    /// 위젯에서 항목을 누르면 앱이 열리고 그 원문을 앱 안 사파리로 보여 준다.
    static func open(_ url: String) -> URL {
        var c = URLComponents()
        c.scheme = scheme
        c.host = "open"
        c.queryItems = [URLQueryItem(name: "url", value: url)]
        return c.url!
    }

    static func target(from url: URL) -> URL? {
        guard url.scheme == scheme, url.host == "open",
              let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "url" })?.value,
              let target = URL(string: raw), ["https", "http"].contains(target.scheme ?? "") else { return nil }
        return target
    }
}
