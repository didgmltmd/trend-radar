import Foundation

// GitHub Pages에 올라가는 JSON 두 개의 모양. 수집기(collector/collect.py)와 브리핑 변환기(tools/publish_briefing.py)가 만든다.
// 서버 쪽에서 필드를 더해도 앱이 깨지지 않게, 꼭 있어야 하는 것 말고는 모두 선택 값으로 받는다.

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
}

struct ExplainStore: Codable {
    var version: Int
    var items: [String: Explanation]
    var updatedAt: String?
}

/// 앱과 위젯이 함께 쓰는 한 번 받아 온 결과. 받기에 실패하면 마지막으로 받은 것을 그대로 보여 준다.
struct Snapshot: Codable {
    var feed: Feed?
    var briefing: Briefing?
    var explain: ExplainStore?
    var fetchedAt: Date
    var failed: Bool

    static let empty = Snapshot(feed: nil, briefing: nil, explain: nil, fetchedAt: .distantPast, failed: true)

    func explanation(_ item: TrendItem) -> Explanation? { explain?.items[item.id] }
}
