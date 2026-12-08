import Foundation

// GitHub Pages에 올라가는 JSON 세 개의 모양. 수집기(collector/collect.py)·브리핑 변환기(tools/publish_briefing.py)·
// 설명 생성기(tools/explain.py)가 만든다.
// 서버 쪽에서 필드를 더해도 앱이 깨지지 않게, 꼭 있어야 하는 것 말고는 모두 선택 값으로 받는다.
// 새로 더하는 필드는 모두 `var …: T?`로 둔다(옛 캐시 snapshot-v2.json을 그대로 읽게).

struct Feed: Codable {
    var version: Int
    var generatedAt: String
    var date: String
    var historyDays: Int?
    var sources: [SourceStatus]
    var hot: [TrendItem]
    var topics: [Topic]
    var github: [TrendItem]?
    var hackernews: [TrendItem]?
    var hfModels: [TrendItem]?
    var papers: [TrendItem]?
    var releases: [TrendItem]?
    var fresh: [TrendItem]?
}

struct SourceStatus: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var ok: Bool
    var count: Int
    var error: String?
}

struct TrendItem: Codable, Identifiable, Hashable {
    var id: String
    var source: String
    var title: String
    var subtitle: String?
    var url: String
    var value: Double?
    var metric: String?
    var topics: [String]?
    var language: String?
    var stars: Int?
    var discussUrl: String?
    var version: String?
    var publishedAt: String?
    var isNew: Bool?
    var streakDays: Int?
    var publisher: String?
    var comments: Int?
    var firstSeen: String?     // [모델 추가] hot에만 있다
    var createdAt: String?     // [모델 추가] HN·HF
    var likes: Int?            // [모델 추가] HF
    var downloads: Int?        // [모델 추가] HF
}

struct Topic: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var today: Int
    var average: Double?
    var change: Double?
    var series: [TopicPoint]
    var examples: [String]
}

struct TopicPoint: Codable, Hashable {
    var date: String
    var value: Int
}

struct Briefing: Codable {
    var title: String
    var date: String?
    var headline: [String]
    var tryNow: [BriefingPick]
    var watch: [BriefingNote]
    var reference: [BriefingNote]
    var trending: [BriefingRepo]?
    var unchecked: [String]?
    var headlineShort: [String]?   // [서버 제안] 없으면 nil
}

struct BriefingPick: Codable, Hashable, Identifiable {
    var id: String { name }
    var name: String
    var summary: String
    var what: String?
    var tryIt: String?
    var note: String?
    var links: [String]
}

struct BriefingNote: Codable, Hashable, Identifiable {
    var id: String { name + "|" + String(text.prefix(20)) }
    var name: String
    var text: String
    var links: [String]
}

struct BriefingRepo: Codable, Hashable, Identifiable {
    var id: String { repo }
    var repo: String
    var summary: String
    var language: String
    var starsToday: String
}

/// 기술 설명(tools/explain.py가 원문을 근거로 만든다). 원문으로 알 수 없는 칸은 비어 있다.
struct Explanation: Codable, Hashable {
    var id: String
    var name: String?
    var oneLine: String
    var what: String
    var whyGood: String?
    var whyHot: String?
    var useCases: [String]?
    var vsBefore: String?
    var tryIt: String?
    var url: String?
    var generatedAt: String?
    var basis: [String]?       // [모델 추가] "README", "HN 댓글" …
    var source: String?        // [모델 추가]
}

struct ExplainStore: Codable {
    var version: Int
    var items: [String: Explanation]
    var updatedAt: String?
}

// MARK: - X 소식 (x-feed.json)

/// 공개 저장소 밖의 PC 쪽 도구가 하루 한 번 만드는 앱용 파일. 잠가서(XFeedSeal) 공개 주소에 올리고 앱이 열쇠로 푼다.
/// 원문 전문은 들어 있지 않다(한국어 한 줄 요약·작성자·반응 수·주소만). 반응이 큰 순서(서버 순서) 그대로 보여 준다.
/// 수집기가 칸을 비우거나 빼도 깨지지 않게 id 말고는 모두 선택 값으로 받는다.
struct XFeed: Codable, Hashable {
    var generatedAt: String?   // 한국 시각 "2026-12-08T09:13:00+09:00"
    var window: XWindow?
    var count: Int?
    var items: [XPost]?
}

/// 모은 기간. 보통 24시간, 한국 시간 월요일에는 주말을 덮도록 72시간.
struct XWindow: Codable, Hashable {
    var hours: Int?
    var from: String?
    var to: String?
}

struct XPost: Codable, Hashable, Identifiable {
    var id: String
    var url: String?           // X 원문 주소 "https://x.com/<계정>/status/<번호>"
    var authorName: String?
    var handle: String?        // "@" 없이
    var createdAt: String?     // UTC "2026-12-07T23:41:00Z"
    var summary: String?       // 한국어 한 줄 요약. 만들지 못했으면 빈 글
    var likes: Int?
    var reposts: Int?
    var links: [String]?       // 글이 건 바깥 링크
}

/// 앱이 받아 둔 X 소식. 받기에 실패하면 마지막으로 받은 것을 그대로 보여 준다(Snapshot과 같은 방식).
struct XSnapshot: Codable {
    var feed: XFeed?
    var fetchedAt: Date?           // 마지막으로 받기에 성공한 때
    var failure: LoadFailure?      // 이번 받기의 실패 이유(성공하면 nil)

    static let empty = XSnapshot(feed: nil, fetchedAt: nil, failure: nil)
}

// MARK: - 목록·실패·브리핑 구역

/// 피드 안의 목록 이름. 딥링크 `list=`와 넘기기 범위에 쓴다.
enum FeedListKey: String, Codable, Hashable, CaseIterable {
    case hot, fresh, releases, github, hackernews, hfModels, papers

    var label: String {
        switch self {
        case .hot: return "지금 뜨는"
        case .fresh: return "새로 나온"
        case .releases: return "릴리스"
        case .github: return "GitHub"
        case .hackernews: return "Hacker News"
        case .hfModels: return "HF 모델"
        case .papers: return "논문"
        }
    }
}

/// 받기 실패 이유. 원인별로 빈 화면 문구를 고른다.
enum LoadFailure: String, Codable, Hashable {
    case offline, notFound, server, decode
}

enum BriefingSection: String, Codable, Hashable, CaseIterable {
    case tryNow, watch, reference

    var title: String {
        switch self {
        case .tryNow: return "써 볼 것"
        case .watch: return "지켜볼 것"
        case .reference: return "참고할 것"
        }
    }
}

/// 피드 항목의 원문 주소가 브리핑 어느 줄의 링크와 같은지.
struct BriefingMention: Hashable {
    var date: String?
    var section: BriefingSection
    var index: Int
}

// MARK: - Snapshot

/// 앱과 위젯이 함께 쓰는 한 번 받아 온 결과. 받기에 실패하면 마지막으로 받은 것을 그대로 보여 준다.
struct Snapshot: Codable {
    var feed: Feed?
    var briefing: Briefing?
    var explain: ExplainStore?
    var fetchedAt: Date
    var failed: Bool                       // feed 실패(옛 캐시 호환)
    var feedFailure: LoadFailure?
    var briefingFailure: LoadFailure?
    var explainFailure: LoadFailure?
    var feedFetchedAt: Date?

    static let empty = Snapshot(feed: nil, briefing: nil, explain: nil, fetchedAt: .distantPast, failed: true,
                                feedFailure: nil, briefingFailure: nil, explainFailure: nil, feedFetchedAt: nil)

    func explanation(_ item: TrendItem) -> Explanation? { explain?.items[item.id] }

    /// 서버가 준 순서 그대로의 목록. 없으면 빈 배열.
    func list(_ key: FeedListKey) -> [TrendItem] {
        guard let feed else { return [] }
        switch key {
        case .hot: return feed.hot
        case .fresh: return feed.fresh ?? []
        case .releases: return feed.releases ?? []
        case .github: return feed.github ?? []
        case .hackernews: return feed.hackernews ?? []
        case .hfModels: return feed.hfModels ?? []
        case .papers: return feed.papers ?? []
        }
    }

    /// 새로 나온 글과 릴리스를 올라온 시각 최신순으로. 시각을 모르는 것은 뒤로, 같으면 서버 순서.
    var freshAndReleases: [TrendItem] {
        let merged = list(.fresh) + list(.releases)
        let keyed = merged.enumerated().map { (offset: $0.offset, item: $0.element, date: TimeText.date($0.element.publishedAt)) }
        let sorted = keyed.sorted { a, b in
            switch (a.date, b.date) {
            case let (da?, db?):
                if da != db { return da > db }
                return a.offset < b.offset
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                return a.offset < b.offset
            }
        }
        return sorted.map { $0.item }
    }

    /// 피드의 모든 항목. 같은 id는 한 번만, hot이 먼저.
    func allItems() -> [TrendItem] {
        let order: [FeedListKey] = [.hot, .github, .hackernews, .hfModels, .papers, .fresh, .releases]
        var seen = Set<String>()
        var result: [TrendItem] = []
        for key in order {
            for item in list(key) where !seen.contains(item.id) {
                seen.insert(item.id)
                result.append(item)
            }
        }
        return result
    }

    /// id로 먼저 찾고, 없으면 원문 주소로 찾는다.
    func findItem(id: String?, url: String?) -> TrendItem? {
        let items = allItems()
        if let id, !id.isEmpty, let hit = items.first(where: { $0.id == id }) { return hit }
        guard let url, !url.isEmpty else { return nil }
        if let hit = items.first(where: { $0.url == url }) { return hit }
        let key = Self.urlKey(url)
        return items.first(where: { Self.urlKey($0.url) == key })
    }

    /// "오늘 처음" / "N일째". 같은 id가 hot에 있을 때만.
    func status(of item: TrendItem) -> ItemStatus? {
        StatusText.of(item, hot: feed?.hot ?? [])
    }

    /// 브리핑 써 볼 것 → 지켜볼 것 → 참고할 것 순서로 같은 주소의 링크를 찾는다.
    func briefingMention(url: String) -> BriefingMention? {
        guard let briefing, !url.isEmpty else { return nil }
        let key = Self.urlKey(url)
        func matches(_ links: [String]) -> Bool {
            links.contains { $0 == url || Self.urlKey($0) == key }
        }
        if let i = briefing.tryNow.firstIndex(where: { matches($0.links) }) {
            return BriefingMention(date: briefing.date, section: .tryNow, index: i)
        }
        if let i = briefing.watch.firstIndex(where: { matches($0.links) }) {
            return BriefingMention(date: briefing.date, section: .watch, index: i)
        }
        if let i = briefing.reference.firstIndex(where: { matches($0.links) }) {
            return BriefingMention(date: briefing.date, section: .reference, index: i)
        }
        return nil
    }

    func topicName(_ id: String) -> String? {
        feed?.topics.first(where: { $0.id == id })?.name
    }

    /// 주소 비교용: 앞뒤 공백과 끝의 "/"만 무시한다.
    private static func urlKey(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }
}
