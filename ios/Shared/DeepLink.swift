import Foundation

// 위젯 → 앱 딥링크(명세 B-3). host는 item·open·feed·today·refresh 다섯 개만 받는다.
// url 인자는 http/https만 받는다.

enum DeepLinkTarget: Equatable {
    case item(id: String?, list: FeedListKey?, url: URL?, title: String?, source: String?)
    case feed(list: FeedListKey, onlyNew: Bool)
    case briefing(headline: Int?, pick: Int?)
    case refresh
}

enum DeepLink {
    static let scheme = "trendradar"

    /// trendradar://item?id=&list=&url=&title=&source=  (title = 화면에 보이는 이름)
    static func item(_ item: TrendItem, list: FeedListKey, ex: Explanation?) -> URL {
        let title = String(ItemText.name(item, ex).prefix(120))
        return make(host: "item", [
            ("id", item.id),
            ("list", list.rawValue),
            ("url", item.url),
            ("title", title),
            ("source", item.source),
        ])
    }

    /// trendradar://feed?list=hot|fresh[&only=new]
    static func feed(_ list: FeedListKey, onlyNew: Bool = false) -> URL {
        make(host: "feed", [
            ("list", list.rawValue),
            ("only", onlyNew ? "new" : nil),
        ])
    }

    /// trendradar://today[?h=0..2 | pick=0..]
    static func briefing(headline: Int? = nil, pick: Int? = nil) -> URL {
        make(host: "today", [
            ("h", headline.map { String($0) }),
            ("pick", pick.map { String($0) }),
        ])
    }

    /// trendradar://refresh
    static var refresh: URL {
        make(host: "refresh", [])
    }

    /// 딥링크를 해석한다. 모르는 host·잘못된 인자는 nil(무시).
    static func parse(_ url: URL) -> DeepLinkTarget? {
        guard url.scheme?.lowercased() == scheme, let host = url.host?.lowercased() else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            Clean.text(items.first(where: { $0.name == name })?.value)
        }

        switch host {
        case "item":
            let id = value("id")
            let link = httpURL(value("url"))
            guard id != nil || link != nil else { return nil }
            return .item(id: id,
                         list: value("list").flatMap { FeedListKey(rawValue: $0) },
                         url: link,
                         title: value("title"),
                         source: value("source"))
        case "open":
            guard let link = target(from: url) else { return nil }
            return .item(id: nil, list: nil, url: link, title: nil, source: nil)
        case "feed":
            let list = value("list").flatMap { FeedListKey(rawValue: $0) } ?? .hot
            return .feed(list: list, onlyNew: value("only") == "new")
        case "today":
            var headline = value("h").flatMap { Int($0) }
            if let h = headline, !(0...2).contains(h) { headline = nil }
            var pick = value("pick").flatMap { Int($0) }
            if let p = pick, p < 0 { pick = nil }
            return .briefing(headline: headline, pick: pick)
        case "refresh":
            return .refresh
        default:
            return nil
        }
    }

    /// 예전 위젯이 쓰던 주소(trendradar://open?url=). 새 코드에서는 쓰지 않는다.
    static func open(_ url: String) -> URL {
        make(host: "open", [("url", url)])
    }

    /// 예전 주소에서 원문 주소를 꺼낸다(http/https만).
    static func target(from url: URL) -> URL? {
        guard url.scheme?.lowercased() == scheme, url.host?.lowercased() == "open" else { return nil }
        let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "url" })?.value
        return httpURL(raw)
    }

    // MARK: - 도구

    private static func httpURL(_ raw: String?) -> URL? {
        guard let raw = Clean.text(raw), let link = URL(string: raw),
              let s = link.scheme?.lowercased(), s == "https" || s == "http" else { return nil }
        return link
    }

    /// 영문·숫자·"-._~"만 그대로 두고 나머지는 모두 퍼센트 인코딩한다("&", "+", "=", 한글 포함).
    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    private static func make(host: String, _ pairs: [(String, String?)]) -> URL {
        var c = URLComponents()
        c.scheme = scheme
        c.host = host
        var items: [URLQueryItem] = []
        for pair in pairs {
            guard let raw = pair.1 else { continue }
            let encoded = raw.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
            items.append(URLQueryItem(name: pair.0, value: encoded))
        }
        c.percentEncodedQueryItems = items.isEmpty ? nil : items
        return c.url ?? URL(string: "\(scheme)://\(host)")!
    }
}
