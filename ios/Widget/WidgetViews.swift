import SwiftUI
import WidgetKit

// 위젯 화면. 배경은 앱 아이콘과 같은 남색 레이더 면, 글자는 흰색.
// 줄 수·줄 높이를 고정해 제목 길이가 달라도 모양이 출렁이지 않게 한다.

// MARK: - 지금 뜨는 기술

struct HotWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TrendEntry

    private var hot: [TrendItem] { entry.snapshot.feed?.hot ?? [] }

    var body: some View {
        if entry.snapshot.feed == nil || hot.isEmpty {
            switch family {
            case .accessoryInline: Text("기술 레이더")
            case .accessoryRectangular: AccessoryEmpty()
            default: WidgetEmpty(isPlaceholder: entry.isPlaceholder)
            }
        } else {
            switch family {
            case .systemSmall: small
            case .systemLarge: large
            case .systemExtraLarge: extraLarge
            case .accessoryRectangular: rectangular
            case .accessoryInline: Text("지금 뜨는 · " + ItemText.title(hot[0]))
            default: medium
            }
        }
    }

    // 2×2: 1위 하나를 크게
    private var small: some View {
        let top = hot[0]
        return VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "지금 뜨는", snapshot: entry.snapshot, showTime: false)
            Spacer(minLength: 8)
            SourceBadge(source: top.source, size: 26)
                .padding(.bottom, 8)
            Text(ItemText.title(top))
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            HStack {
                MetricPill(text: MetricText.compact(top), onDark: true)
                Spacer(minLength: 0)
            }
        }
        .widgetURL(DeepLink.open(top.url))
    }

    // 4×2: 세 줄을 큰 글씨로
    private var medium: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "지금 뜨는 기술", snapshot: entry.snapshot, showTime: true)
                .padding(.bottom, 10)
            VStack(spacing: 0) {
                ForEach(Array(hot.prefix(3).enumerated()), id: \.element.id) { i, item in
                    Link(destination: DeepLink.open(item.url)) {
                        HotLine(item: item, line: ItemText.oneLine(item, entry.snapshot), titleSize: 15)
                    }
                    .frame(maxHeight: .infinity)
                    if i < 2 { Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5) }
                }
            }
        }
    }

    // 4×4: 1위를 크게 + 2~5위 + 주제 추세
    private var large: some View {
        let top = hot[0]
        return VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "지금 뜨는 기술", snapshot: entry.snapshot, showTime: true)
                .padding(.bottom, 12)
            Link(destination: DeepLink.open(top.url)) {
                HStack(alignment: .top, spacing: 12) {
                    SourceBadge(source: top.source, size: 36)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ItemText.title(top))
                            .font(.system(size: 19, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(ItemText.oneLine(top, entry.snapshot))
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)
                        MetricPill(text: MetricText.compact(top), onDark: true)
                    }
                }
                .padding(12)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.bottom, 6)
            VStack(spacing: 0) {
                ForEach(Array(hot.dropFirst().prefix(4).enumerated()), id: \.element.id) { i, item in
                    Link(destination: DeepLink.open(item.url)) {
                        HotLine(item: item, line: ItemText.oneLine(item, entry.snapshot), titleSize: 14)
                    }
                    .frame(maxHeight: .infinity)
                    if i < 3 { Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5) }
                }
            }
            TopicStrip(topics: Array((entry.snapshot.feed?.topics ?? []).prefix(3)))
                .padding(.top, 8)
        }
    }

    // 아이패드 가로 4칸: 왼쪽은 1위를 설명과 함께 크게, 오른쪽은 2~6위
    private var extraLarge: some View {
        let top = hot[0]
        let ex = entry.snapshot.explanation(top)
        return VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "지금 뜨는 기술", snapshot: entry.snapshot, showTime: true)
                .padding(.bottom, 12)
            HStack(alignment: .top, spacing: 16) {
                Link(destination: DeepLink.open(top.url)) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            SourceBadge(source: top.source, size: 34)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(ItemText.title(top))
                                    .font(.system(size: 20, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(MetricText.compact(top))
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(Brand.soft)
                            }
                        }
                        Text(ex?.oneLine ?? ItemText.detail(top))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        if let what = ex?.what {
                            Text(what)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(4)
                        }
                        if let hotWhy = ex?.whyHot {
                            Label { Text(hotWhy).lineLimit(2) } icon: { Image(systemName: "flame.fill") }
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Brand.soft)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                VStack(spacing: 0) {
                    ForEach(Array(hot.dropFirst().prefix(5).enumerated()), id: \.element.id) { i, item in
                        Link(destination: DeepLink.open(item.url)) {
                            HotLine(item: item, line: ItemText.oneLine(item, entry.snapshot), titleSize: 14)
                        }
                        .frame(maxHeight: .infinity)
                        if i < 4 { Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var rectangular: some View {
        let top = hot[0]
        return VStack(alignment: .leading, spacing: 1) {
            Label("지금 뜨는 · \(SourceStyle.short(top.source))", systemImage: "dot.radiowaves.left.and.right")
                .font(.caption2.weight(.semibold))
                .widgetAccentable()
            Text(ItemText.title(top))
                .font(.headline)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(DeepLink.open(top.url))
    }
}

/// 위젯 한 줄: 출처 표시 · 제목/보조 · 지표
struct HotLine: View {
    let item: TrendItem
    var line: String
    var titleSize: CGFloat = 15

    var body: some View {
        HStack(spacing: 10) {
            SourceBadge(source: item.source, size: titleSize + 11)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(ItemText.title(item))
                        .font(.system(size: titleSize, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if item.isNew == true {
                        Text("NEW")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(Brand.deep)
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(Brand.soft, in: Capsule())
                    }
                }
                Text(line)
                    .font(.system(size: titleSize - 3, weight: .medium))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(MetricText.compact(item))
                .font(.system(size: titleSize - 2, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 오늘의 세 줄

struct BriefingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TrendEntry

    var body: some View {
        if let b = entry.snapshot.briefing, !b.headline.isEmpty {
            let big = family == .systemLarge || family == .systemExtraLarge
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Label("오늘의 세 줄", systemImage: "sun.max.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(dayLabel(b.date))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.bottom, big ? 14 : 8)
                ForEach(Array(b.headline.prefix(3).enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(i + 1)")
                            .font(.system(size: big ? 13 : 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(Brand.deep)
                            .frame(width: big ? 22 : 18, height: big ? 22 : 18)
                            .background(Brand.soft, in: Circle())
                        Text(line)
                            .font(.system(size: big ? 15 : 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(big ? 4 : 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .widgetURL(URL(string: "\(DeepLink.scheme)://today"))
        } else {
            WidgetEmpty(isPlaceholder: entry.isPlaceholder)
        }
    }

    private func dayLabel(_ date: String?) -> String {
        guard let date else { return "" }
        let today = ISO8601DateFormatter.string(from: Date(), timeZone: TimeZone(identifier: "Asia/Seoul")!,
                                                formatOptions: [.withFullDate])
        if date == today { return "오늘 아침" }
        let parts = date.split(separator: "-")
        return parts.count == 3 ? "\(Int(parts[1]) ?? 0)월 \(Int(parts[2]) ?? 0)일" : date
    }
}

// MARK: - 조각

struct WidgetHeader: View {
    let title: String
    let snapshot: Snapshot
    let showTime: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 5) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Brand.soft)
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
            Spacer(minLength: 4)
            if showTime, let t = TimeText.date(snapshot.feed?.generatedAt) {
                HStack(spacing: 3) {
                    if snapshot.failed {
                        Image(systemName: "wifi.slash").font(.system(size: 9, weight: .bold))
                    }
                    Text(TimeText.short(t))
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(snapshot.failed ? Color.orange : Color.white.opacity(0.55))
            }
        }
    }
}

struct TopicStrip: View {
    let topics: [Topic]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(topics) { t in
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(changeText(t))
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle((t.change ?? 0) > 0 ? Brand.soft : .white.opacity(0.6))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func changeText(_ t: Topic) -> String {
        guard let c = t.change else { return "\(t.today)건" }
        if c >= 0.5 { return "\(t.today)건 ▲\(Int(c.rounded()))" }
        if c <= -0.5 { return "\(t.today)건 ▼\(Int((-c).rounded()))" }
        return "\(t.today)건"
    }
}

struct WidgetEmpty: View {
    let isPlaceholder: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: isPlaceholder ? "dot.radiowaves.left.and.right" : "wifi.exclamationmark")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Brand.soft)
            Text(isPlaceholder ? "새 소식을 받는 중" : "아직 받은 소식이 없어요")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
            Text("인터넷에 연결되면 자동으로 채워져요")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct AccessoryEmpty: View {
    var body: some View {
        VStack(alignment: .leading) {
            Text("기술 레이더").font(.caption2.weight(.semibold))
            Text("소식을 받는 중").font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
