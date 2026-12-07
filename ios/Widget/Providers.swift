import SwiftUI
import WidgetKit

// 위젯 타임라인(명세 E-7). 지금 시각(Date())은 이 파일에서만 부르고, 위젯 뷰는 entry.date만 쓴다.
// 앱과 위젯은 캐시를 나눠 쓰지 않는다(App Group 없음). 위젯은 자기 캐시에 필요한 부분만 받는다.

// MARK: - 엔트리

struct FeedEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
    /// 돌려 보이기 차례(지금 뜨는 small·잠금 화면 직사각형·한 줄만 쓴다)
    let rotation: Int
    let isPlaceholder: Bool
}

struct BriefingEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
    let isPlaceholder: Bool
}

// MARK: - 지금 뜨는·새로 나온

/// feed와 explain만 받는다(브리핑은 캐시 그대로).
struct FeedProvider: TimelineProvider {
    private static let parts: Set<FeedPart> = [.feed, .explain]

    func placeholder(in context: Context) -> FeedEntry {
        FeedEntry(date: Date(), snapshot: FeedStore.cached() ?? Snapshot.empty, rotation: 0, isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (FeedEntry) -> Void) {
        if context.isPreview, let cached = FeedStore.cached() {
            completion(FeedEntry(date: Date(), snapshot: cached, rotation: 0, isPlaceholder: false))
            return
        }
        Task {
            let snap = await FeedStore.load(parts: Self.parts)
            completion(FeedEntry(date: Date(), snapshot: snap, rotation: 0, isPlaceholder: false))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FeedEntry>) -> Void) {
        Task {
            let snap = await FeedStore.load(parts: Self.parts)
            let now = Date()
            let generatedAt = TimeText.date(snap.feed?.generatedAt)
            let failed = snap.feed == nil || snap.feedFailure != nil
            let next = TimelinePlan.feedNextRequest(now: now, generatedAt: generatedAt, failed: failed)
            let plan = TimelinePlan.feedEntries(now: now, generatedAt: generatedAt, until: next)
            let entries = plan.map { slot in
                FeedEntry(date: slot.date, snapshot: snap, rotation: slot.rotation, isPlaceholder: false)
            }
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }
}

// MARK: - 아침 브리핑

/// briefing만 받는다(explain 273KB를 받지 않아 위젯 확장 메모리를 아낀다).
struct BriefingProvider: TimelineProvider {
    private static let parts: Set<FeedPart> = [.briefing]

    func placeholder(in context: Context) -> BriefingEntry {
        BriefingEntry(date: Date(), snapshot: FeedStore.cached() ?? Snapshot.empty, isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (BriefingEntry) -> Void) {
        if context.isPreview, let cached = FeedStore.cached() {
            completion(BriefingEntry(date: Date(), snapshot: cached, isPlaceholder: false))
            return
        }
        Task {
            let snap = await FeedStore.load(parts: Self.parts)
            completion(BriefingEntry(date: Date(), snapshot: snap, isPlaceholder: false))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BriefingEntry>) -> Void) {
        Task {
            let snap = await FeedStore.load(parts: Self.parts)
            let now = Date()
            let next = TimelinePlan.briefingNextRequest(now: now, briefingDate: snap.briefing?.date)
            let entries = TimelinePlan.briefingEntries(now: now).map { date in
                BriefingEntry(date: date, snapshot: snap, isPlaceholder: false)
            }
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }
}

// MARK: - 계획(순수 함수)

/// 타임라인 시각 계산. 지금 시각을 인자로 받아 시험하기 쉽게 둔다.
enum TimelinePlan {
    /// 돌려 보이기 간격 20분, 한 번에 최대 6칸
    static let rotationInterval: TimeInterval = 20 * 60
    static let maxRotationSlots = 6
    /// 수집 주기(3시간) + 올리는 시간 여유 15분
    static let collectGap: TimeInterval = 3 * 3600 + 15 * 60
    static let minWait: TimeInterval = 30 * 60
    static let maxWait: TimeInterval = 2 * 3600
    static let failedWait: TimeInterval = 45 * 60
    /// 신선도 경계·자정 엔트리는 24시간 안의 것만
    static let horizon: TimeInterval = 24 * 3600

    /// 다음 요청: generatedAt + 3시간 15분을 [지금+30분, 지금+2시간]으로 묶는다. 실패(또는 시각을 모름)면 지금+45분.
    static func feedNextRequest(now: Date, generatedAt: Date?, failed: Bool) -> Date {
        guard !failed, let generatedAt else { return now.addingTimeInterval(failedWait) }
        let target = generatedAt.addingTimeInterval(collectGap)
        let lower = now.addingTimeInterval(minWait)
        let upper = now.addingTimeInterval(maxWait)
        return min(max(target, lower), upper)
    }

    /// ① 지금부터 20분 간격 돌림 슬롯(다음 요청 전까지, 최대 6개, rotation = k)
    /// ② generatedAt + 4시간, + 12시간(신선도 경계) ③ 다음 KST 자정.
    /// ②③은 지금보다 뒤이고 24시간 안일 때만 넣고, rotation은 그 시각 직전 슬롯 값을 쓴다.
    static func feedEntries(now: Date, generatedAt: Date?, until next: Date) -> [(date: Date, rotation: Int)] {
        var slots: [(date: Date, rotation: Int)] = []
        for k in 0..<maxRotationSlots {
            let d = now.addingTimeInterval(Double(k) * rotationInterval)
            if k > 0 && d >= next { break }
            slots.append((date: d, rotation: k))
        }

        var marks: [Date] = []
        if let generatedAt {
            marks.append(generatedAt.addingTimeInterval(Freshness.agingAfter))
            marks.append(generatedAt.addingTimeInterval(Freshness.staleAfter))
        }
        marks.append(TimeText.nextKSTMidnight(after: now))

        var result = slots
        let limit = now.addingTimeInterval(horizon)
        for mark in marks where mark > now && mark <= limit {
            if result.contains(where: { abs($0.date.timeIntervalSince(mark)) < 1 }) { continue }
            let rotation = slots.last(where: { $0.date <= mark })?.rotation ?? 0
            result.append((date: mark, rotation: rotation))
        }
        return result.sorted { $0.date < $1.date }
    }

    /// 오늘(KST) 브리핑이 있으면 다음 날 09:40. 없으면 9시 전은 오늘 09:40, 9~14시는 지금+30분, 그 뒤는 지금+3시간.
    static func briefingNextRequest(now: Date, briefingDate: String?) -> Date {
        let tomorrowStart = TimeText.nextKSTMidnight(after: now)
        let morning: TimeInterval = 9 * 3600 + 40 * 60
        if TimeText.dayLabel(briefingDate, now: now) == .today {
            return tomorrowStart.addingTimeInterval(morning)
        }
        let hour = TimeText.kstHour(now)
        if hour < 9 {
            // KST는 서머타임이 없어 하루 = 24시간
            return tomorrowStart.addingTimeInterval(morning - 24 * 3600)
        }
        if hour < 14 {
            return now.addingTimeInterval(30 * 60)
        }
        return now.addingTimeInterval(3 * 3600)
    }

    /// 지금, 다음 KST 자정, 그다음 자정(머리 날짜가 "오늘 아침" → "어제" → "12월 5일"로 바뀌게)
    static func briefingEntries(now: Date) -> [Date] {
        let first = TimeText.nextKSTMidnight(after: now)
        let second = TimeText.nextKSTMidnight(after: first)
        return [now, first, second]
    }

    /// 돌려 보이기 후보: hot 위에서부터 설명 있는 것 4개. 설명 있는 것이 없으면 상위 4개.
    static func rotationCandidates(_ snap: Snapshot) -> [TrendItem] {
        let hot = snap.list(.hot)
        let explained = hot.filter { ItemText.isExplained(snap.explanation($0)) }
        if !explained.isEmpty { return Array(explained.prefix(4)) }
        return Array(hot.prefix(4))
    }
}
