import Foundation

// 시각 글(명세 D-0-1 8번, C-4). 위젯은 `now:`에 늘 entry.date를 넘긴다(Date()를 직접 부르지 않는다).

enum TimeText {
    static let kst: TimeZone = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 9 * 3600) ?? .current

    // MARK: 읽기

    /// 서버가 쓰는 세 형식을 차례로 읽는다(초 없음 / 초 / 밀리초, 끝은 "+09:00"이나 "Z").
    private static let parsers: [DateFormatter] = {
        let formats = [
            "yyyy-MM-dd'T'HH:mmXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
        ]
        var result: [DateFormatter] = []
        for format in formats {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.calendar = Calendar(identifier: .gregorian)
            f.timeZone = TimeZone(secondsFromGMT: 0)
            f.dateFormat = format
            result.append(f)
        }
        return result
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let isoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func date(_ s: String?) -> Date? {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        for parser in parsers {
            if let d = parser.date(from: s) { return d }
        }
        return isoPlain.date(from: s) ?? isoFraction.date(from: s)
    }

    // MARK: 쓰기 도구

    private static func formatter(_ format: String, zone: TimeZone, posix: Bool = false) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: posix ? "en_US_POSIX" : "ko_KR")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.dateFormat = format
        return f
    }

    private static let localHourMinute = formatter("a h:mm", zone: .autoupdatingCurrent)       // 오전 9:13
    private static let localHourMinute24 = formatter("H:mm", zone: .autoupdatingCurrent)      // 18:13
    private static let localMonthDay = formatter("M월 d일", zone: .autoupdatingCurrent)        // 12월 4일
    private static let kstDayFormatter = formatter("yyyy-MM-dd", zone: kst, posix: true)
    private static let kstLongDay = formatter("M월 d일 EEEE", zone: kst)                      // 12월 6일 일요일
    private static let kstMonthDay = formatter("M월 d일", zone: kst)

    private static var localCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .autoupdatingCurrent
        return c
    }

    private static let kstCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = kst
        return c
    }()

    private static func isYesterday(_ d: Date, now: Date, calendar: Calendar) -> Bool {
        guard let y = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
        return calendar.isDate(d, inSameDayAs: y)
    }

    // MARK: 시각 글

    /// 오늘 "오전 8:37" / 어제 "어제 오후 11:02" / 그 전 "12월 4일"
    static func clock(_ d: Date, now: Date) -> String {
        let cal = localCalendar
        if cal.isDate(d, inSameDayAs: now) { return localHourMinute.string(from: d) }
        if isYesterday(d, now: now, calendar: cal) { return "어제 " + localHourMinute.string(from: d) }
        return localMonthDay.string(from: d)
    }

    /// 위젯 머리 시각: 오늘 "오전 9:13" / 어제 "어제 18:13" / 그 전 "12월 4일"
    static func widgetClock(_ d: Date, now: Date) -> String {
        let cal = localCalendar
        if cal.isDate(d, inSameDayAs: now) { return localHourMinute.string(from: d) }
        if isYesterday(d, now: now, calendar: cal) { return "어제 " + localHourMinute24.string(from: d) }
        return localMonthDay.string(from: d)
    }

    /// 앱에서 쓰는 짧은 시각 = clock(d, now: Date())
    static func short(_ d: Date) -> String {
        clock(d, now: Date())
    }

    /// "N분 전 / N시간 전 / 어제 / 12월 4일". 읽지 못하면 "".
    /// 1분이 안 됐어도 "1분 전"으로 쓴다(D-7 금지 문구 '방금', I-1 문구 점검).
    static func relative(_ s: String?, now: Date = Date()) -> String {
        guard let d = date(s) else { return "" }
        let seconds = now.timeIntervalSince(d)
        if seconds < 3600 { return "\(max(1, Int(seconds / 60)))분 전" }
        let cal = localCalendar
        let hours = Int(seconds / 3600)
        if cal.isDate(d, inSameDayAs: now) { return "\(hours)시간 전" }
        if isYesterday(d, now: now, calendar: cal) {
            return hours < 12 ? "\(hours)시간 전" : "어제"
        }
        return localMonthDay.string(from: d)
    }

    // MARK: 날짜(KST)

    /// "2026-12-07"
    static func kstDay(_ d: Date) -> String {
        kstDayFormatter.string(from: d)
    }

    /// 브리핑 날짜("2026-12-06")가 오늘·어제·그 전인지(KST).
    static func dayLabel(_ day: String?, now: Date) -> BriefingDay {
        guard let raw = day?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let date = kstDayFormatter.date(from: raw) else { return .unknown }
        let normalized = kstDay(date)
        let today = kstDay(now)
        if normalized >= today { return .today }
        if let y = kstCalendar.date(byAdding: .day, value: -1, to: now), kstDay(y) == normalized {
            return .yesterday(monthDay(normalized))
        }
        return .older(monthDay(normalized))
    }

    /// "12월 6일 일요일". 읽지 못하면 받은 글 그대로.
    static func longDay(_ day: String) -> String {
        guard let d = kstDayFormatter.date(from: day.trimmingCharacters(in: .whitespacesAndNewlines)) else { return day }
        return kstLongDay.string(from: d)
    }

    /// "12월 6일". 읽지 못하면 받은 글 그대로.
    static func monthDay(_ day: String) -> String {
        guard let d = kstDayFormatter.date(from: day.trimmingCharacters(in: .whitespacesAndNewlines)) else { return day }
        return kstMonthDay.string(from: d)
    }

    /// d 다음에 오는 KST 자정
    static func nextKSTMidnight(after d: Date) -> Date {
        let start = kstCalendar.startOfDay(for: d)
        return kstCalendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(24 * 3600)
    }

    /// KST 시(0~23)
    static func kstHour(_ d: Date) -> Int {
        kstCalendar.component(.hour, from: d)
    }
}

// MARK: - 브리핑 날짜

enum BriefingDay: Equatable {
    case today, yesterday(String), older(String), unknown

    /// "오늘 아침" / "어제" / "12월 5일" / ""
    var short: String {
        switch self {
        case .today: return "오늘 아침"
        case .yesterday: return "어제"
        case .older(let monthDay): return monthDay
        case .unknown: return ""
        }
    }
}

// MARK: - 신선도 (명세 C-4)

enum Freshness: Equatable {
    case loading, fresh(Date), aging(Date), stale(Date), failed(Date?), none

    /// 4시간 안 = fresh, 4~12시간 = aging, 12시간 넘음 = stale
    static let agingAfter: TimeInterval = 4 * 3600
    static let staleAfter: TimeInterval = 12 * 3600

    /// now는 앱 = Date(), 위젯 = entry.date
    init(snapshot: Snapshot, loading: Bool, now: Date) {
        if loading {
            self = .loading
            return
        }
        guard let feed = snapshot.feed else {
            self = .none
            return
        }
        let generatedAt = TimeText.date(feed.generatedAt)
        if snapshot.failed || snapshot.feedFailure != nil {
            self = .failed(generatedAt)
            return
        }
        guard let generated = generatedAt else {
            self = .none
            return
        }
        let age = now.timeIntervalSince(generated)
        if age < Self.agingAfter {
            self = .fresh(generated)
        } else if age < Self.staleAfter {
            self = .aging(generated)
        } else {
            self = .stale(generated)
        }
    }

    /// 앱 상태 줄 문구(덧붙임 " · N곳은 받지 못했어요" 제외). 지금 시각 기준.
    var text: String { text(now: Date()) }

    /// 앱 상태 줄 문구(덧붙임 제외).
    func text(now: Date) -> String {
        switch self {
        case .loading:
            return "새 소식을 받는 중이에요"
        case .fresh(let d):
            return "\(TimeText.clock(d, now: now))에 모았어요"
        case .aging(let d):
            return "\(Self.hours(from: d, to: now))시간 전에 모은 소식이에요"
        case .stale(let d):
            return "\(TimeText.clock(d, now: now)) 뒤로 새 소식이 없어요"
        case .failed(let d):
            if let d { return "연결되지 않아 \(TimeText.clock(d, now: now)) 소식을 보여 드려요" }
            return "인터넷에 연결되지 않았어요"
        case .none:
            return ""
        }
    }

    /// 좁을 때(큰 글씨) 쓰는 짧은 문구. 지금 시각 기준.
    var shortText: String { shortText(now: Date()) }

    func shortText(now: Date) -> String {
        switch self {
        case .loading:
            return "새 소식을 받는 중이에요"
        case .fresh(let d):
            return "\(TimeText.clock(d, now: now))에 모았어요"
        case .aging(let d):
            return "\(Self.hours(from: d, to: now))시간 전에 모았어요"
        case .stale(let d):
            return "\(TimeText.clock(d, now: now))에 모았어요"
        case .failed:
            return "연결되지 않았어요"
        case .none:
            return ""
        }
    }

    /// 문구 앞 기호. aging = clock, stale = exclamationmark.circle, failed = wifi.slash, 그 밖은 없음.
    var symbol: String? {
        switch self {
        case .aging: return "clock"
        case .stale: return "exclamationmark.circle"
        case .failed: return "wifi.slash"
        case .loading, .fresh, .none: return nil
        }
    }

    /// 오래됨·실패만 경고색
    var isWarning: Bool {
        switch self {
        case .stale, .failed: return true
        case .loading, .fresh, .aging, .none: return false
        }
    }

    /// 위젯 머리 시각 "오전 9:13" / "어제 18:13". 지금 시각 기준(위젯은 widgetTime(now: entry.date)를 쓴다).
    var widgetTime: String? { widgetTime(now: Date()) }

    func widgetTime(now: Date) -> String? {
        switch self {
        case .fresh(let d), .aging(let d), .stale(let d):
            return TimeText.widgetClock(d, now: now)
        case .failed(let d):
            if let d { return TimeText.widgetClock(d, now: now) }
            return nil
        case .loading, .none:
            return nil
        }
    }

    private static func hours(from d: Date, to now: Date) -> Int {
        max(1, Int(now.timeIntervalSince(d) / 3600))
    }
}
