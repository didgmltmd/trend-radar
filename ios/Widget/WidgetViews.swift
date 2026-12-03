import SwiftUI
import WidgetKit

// 위젯 화면. 줄 높이·여백을 고정해 데이터 길이가 달라도 모양이 출렁이지 않게 한다.

struct HotWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TrendEntry

    private var hot: [TrendItem] { entry.snapshot.feed?.hot ?? [] }

    var body: some View {
        Group {
            if entry.isPlaceholder || entry.snapshot.feed == nil {
                switch family {
                case .accessoryInline: Text("기술 레이더")
                case .accessoryRectangular: EmptyRect()
                default: EmptyState(snapshot: entry.snapshot)
                }
            } else {
                switch family {
                case .systemSmall: small
                case .systemMedium: list(count: 3)
                case .systemLarge: large
                case .accessoryRectangular: rectangular
                case .accessoryInline: Text(hot.first?.title ?? "새 소식 없음")
                default: list(count: 3)
                }
            }
        }
        .redacted(reason: entry.isPlaceholder ? .placeholder : [])
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(title: "지금 뜨는", snapshot: entry.snapshot, compact: true)
            if let top = hot.first {
                Spacer(minLength: 0)
                SourceTag(source: top.source)
                Text(top.title)
                    .font(.system(size: 15, weight: .bold))
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                Text(top.metric ?? "")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(hot.first.map { DeepLink.open($0.url) })
    }

    private func list(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "지금 뜨는 기술", snapshot: entry.snapshot, compact: false)
                .padding(.bottom, 8)
            ForEach(Array(hot.prefix(count).enumerated()), id: \.element.id) { i, item in
                Link(destination: DeepLink.open(item.url)) {
                    HotRow(rank: i + 1, item: item)
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "지금 뜨는 기술", snapshot: entry.snapshot, compact: false)
                .padding(.bottom, 8)
            ForEach(Array(hot.prefix(5).enumerated()), id: \.element.id) { i, item in
                Link(destination: DeepLink.open(item.url)) {
                    HotRow(rank: i + 1, item: item)
                }
                .frame(maxHeight: .infinity)
            }
            Divider().padding(.vertical, 6)
            TopicStrip(topics: Array((entry.snapshot.feed?.topics ?? []).prefix(3)))
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("지금 뜨는 · \(SourceStyle.label(hot.first?.source ?? ""))")
                .font(.caption2.weight(.semibold))
                .widgetAccentable()
            Text(hot.first?.title ?? "")
                .font(.headline)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(hot.first.map { DeepLink.open($0.url) })
    }
}

struct BriefingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TrendEntry

    var body: some View {
        if let b = entry.snapshot.briefing, !b.headline.isEmpty {
            VStack(alignment: .leading, spacing: family == .systemLarge ? 10 : 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("오늘의 세 줄").font(.subheadline.weight(.bold))
                    Spacer()
                    Text(dayLabel(b.date)).font(.caption2).foregroundStyle(.secondary)
                }
                ForEach(Array(b.headline.prefix(3).enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1)")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.tint)
                            .frame(width: 12, alignment: .leading)
                        Text(line)
                            .font(family == .systemLarge ? .subheadline : .caption)
                            .lineLimit(family == .systemLarge ? 4 : 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .widgetURL(URL(string: "\(DeepLink.scheme)://today"))
        } else {
            EmptyState(snapshot: entry.snapshot)
                .redacted(reason: entry.isPlaceholder ? .placeholder : [])
        }
    }

    private func dayLabel(_ date: String?) -> String {
        guard let date else { return "" }
        let today = ISO8601DateFormatter.string(from: Date(), timeZone: TimeZone(identifier: "Asia/Seoul")!,
                                                formatOptions: [.withFullDate])
        return date == today ? "오늘 아침" : date
    }
}

// MARK: - 조각

struct WidgetHeader: View {
    let title: String
    let snapshot: Snapshot
    let compact: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.tint)
            Text(title).font(.caption.weight(.bold))
            Spacer(minLength: 2)
            if !compact, let t = TimeText.date(snapshot.feed?.generatedAt) {
                Text(TimeText.short(t))
                    .font(.caption2)
                    .foregroundStyle(snapshot.failed ? AnyShapeStyle(Color.orange) : AnyShapeStyle(.secondary))
            }
        }
    }
}

struct HotRow: View {
    let rank: Int
    let item: TrendItem

    var body: some View {
        HStack(spacing: 10) {
            Text("\(rank)")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(rank <= 3 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: SourceStyle.symbol(item.source))
                    Text(SourceStyle.label(item.source))
                    if item.isNew == true {
                        Text("NEW").fontWeight(.heavy).foregroundStyle(.tint)
                    }
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(item.metric ?? "")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

struct TopicStrip: View {
    let topics: [Topic]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(topics) { t in
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(.system(size: 11, weight: .bold)).lineLimit(1)
                    Text(changeText(t))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle((t.change ?? 0) > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private func changeText(_ t: Topic) -> String {
        guard let c = t.change else { return "\(t.today)건" }
        if c > 0 { return "\(t.today)건 ▲\(Int(c.rounded()))" }
        if c < 0 { return "\(t.today)건 ▼\(Int((-c).rounded()))" }
        return "\(t.today)건"
    }
}

struct SourceTag: View {
    let source: String
    var body: some View {
        Label(SourceStyle.label(source), systemImage: SourceStyle.symbol(source))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
    }
}

struct EmptyState: View {
    let snapshot: Snapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "wifi.exclamationmark").foregroundStyle(.secondary)
            Text("아직 받은 소식이 없어요").font(.footnote.weight(.semibold))
            Text("인터넷에 연결되면 다시 받아 와요").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct EmptyRect: View {
    var body: some View {
        VStack(alignment: .leading) {
            Text("기술 레이더").font(.caption2.weight(.semibold))
            Text("소식을 받는 중").font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
