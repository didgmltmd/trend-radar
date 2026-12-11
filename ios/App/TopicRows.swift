import SwiftUI

// 추세 줄(개편 v3 명세 4장·I9: TopicRow)과 받는 중 자리(TopicSkeleton·TopicDetailSkeleton).
// 모든 줄은 좌우 여백(rowGutter: 카드 안 20)을 스스로 넣는다. 화면은 줄 사이에 Hairline().rowGutter()를 둔다.
// 줄 높이는 글 길이를 따른다(lineLimit(n), 빈 줄을 예약하지 않음). 위아래 안쪽 여백은 줄마다 같다.
// 받는 중 자리(스켈레톤)는 줄과 같은 파일에 둔다. 줄 모양을 바꾸면 스켈레톤도 같은 글자 스타일·줄 수·안쪽 여백으로 맞춘다.

// MARK: - TopicRow

/// 추세 줄: 증권 시세표처럼 왼쪽 이름 rowMain 1줄 · 가운데 Sparkline 72×28(처음 보일 때 그려짐, 늘었으면 signal) ·
/// 오른쪽 칸(폭 64, @ScaledMetric .title3)에 "22" stat(굴러가는 숫자) + "건" fine, 그 아래 TrendDelta(굴러가는 숫자,
/// 비슷함이면 자리만 지킴). 위아래 12. "평소보다 N건 많아요" 문장은 화면에 두지 않는다(구역 제목이 말함, VoiceOver만 읽음).
/// 큰 글씨(AX)는 그래프를 숨기고 이름(2줄까지) 아래에 건수 + TrendDelta 한 줄(비슷함이면 건수만).
struct TopicRow: View {
    private let topic: Topic
    private let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var countWidth: CGFloat = 64

    init(topic: Topic, isSelected: Bool = false) {
        self.topic = topic
        self.isSelected = isSelected
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var trend: TopicTrend { TopicMath.trend(topic) }

    private var rising: Bool {
        if case .up = trend { return true }
        return false
    }

    private var hasHistory: Bool {
        if case .noHistory = trend { return false }
        return true
    }

    var body: some View {
        content
            .padding(.vertical, Space.m)
            .rowGutter()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                        .fill(Palette.accentSoft)
                        .padding(.horizontal, Space.s)
                }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var content: some View {
        if large {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(topic.name)
                    .font(Typo.rowMain)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    count
                    if TrendDelta.shows(trend) {
                        TrendDelta(trend)
                    }
                }
            }
        } else {
            HStack(alignment: .center, spacing: Space.m) {
                Text(topic.name)
                    .font(Typo.rowMain)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if hasHistory {
                    Sparkline(values: topic.series.map { $0.value }, emphasized: rising,
                              color: rising ? Palette.signal : nil)
                        .frame(width: 72, height: 28)
                }
                VStack(alignment: .trailing, spacing: 2) {
                    count
                    TrendDelta(trend)
                }
                .frame(width: countWidth, alignment: .trailing)
            }
        }
    }

    /// "로컬·오픈 모델, 평소보다 4건 많아요, 오늘 25건, 평소 21건". 기록이 하루뿐이면 평소는 뺀다.
    private var accessibilityText: String {
        var text = "\(topic.name), \(TopicMath.sentence(topic)), 오늘 \(topic.today)건"
        if hasHistory, let usual = TopicMath.usual(topic) {
            text += ", 평소 \(usual)건"
        }
        return text
    }

    /// "22" stat ink(굴러가는 숫자) + "건" fine ink3
    private var count: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            RollingNumber(topic.today, font: Typo.stat)
            Text("건")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: - 스켈레톤

/// 추세 탭 첫 받기 자리. 받은 화면과 같은 카드·간격(카드 사이 16):
/// [요약 카드: 위 줄 + 이름 cardTitle + 큰 숫자 자리] → [그래프 카드: 머리 + 칩 줄 자리 36 + 숫자 줄 + 그래프 자리 160]
/// → [주제 카드: 머리 + count × 줄]. 줄 = 이름 rowMain 1줄(폭 45%) | 오른쪽 폭 64에 stat 1줄 + meta 1줄, 위아래 12.
/// 큰 글씨(AX)는 이름 1줄 아래 건수 줄(그래프 없음).
struct TopicSkeleton: View {
    private let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var countWidth: CGFloat = 64
    @ScaledMetric(relativeTo: .subheadline) private var chipHeight: CGFloat = 36

    init(count: Int = 6) {
        self.count = count
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: ACardMetrics.gap) {
            ACard {
                VStack(alignment: .leading, spacing: Space.s) {
                    SkeletonText(font: Typo.eyebrowStrong, lines: 1, widths: [.fixed(120)])
                    SkeletonText(font: Typo.cardTitle, lines: 1, widths: [.fraction(0.5)])
                    SkeletonText(font: ATypo.hero, lines: 1, widths: [.fixed(96)])
                }
                .padding(.horizontal, ACardMetrics.inset)
                .padding(.vertical, ACardMetrics.inset - Space.s)
            }
            ACard {
                VStack(alignment: .leading, spacing: 0) {
                    header(width: 90)
                    SkeletonBlock(height: chipHeight, radius: chipHeight / 2)
                        .padding(.horizontal, ACardMetrics.inset)
                        .padding(.top, Space.m)
                    SkeletonText(font: Typo.figure, lines: 1, widths: [.fixed(80)])
                        .padding(.horizontal, ACardMetrics.inset)
                        .padding(.top, Space.l)
                    SkeletonBlock(height: TopicBarChart.height, radius: Space.s)
                        .padding(.horizontal, ACardMetrics.inset)
                        .padding(.top, Space.m)
                        .padding(.bottom, Space.m)
                }
            }
            ACard {
                VStack(alignment: .leading, spacing: 0) {
                    header(width: 120)
                    ForEach(0..<max(count, 0), id: \.self) { i in
                        if i > 0 { Hairline().rowGutter() }
                        row
                    }
                }
            }
        }
        .padding(.top, Space.m)
    }

    /// ACard 머리 자리(제목 없는 ACard의 위 8 + 12 = 머리 위 20)
    private func header(width: CGFloat) -> some View {
        SkeletonText(font: Typo.sectionTitle, lines: 1, widths: [.fixed(width)])
            .padding(.horizontal, ACardMetrics.inset)
            .padding(.top, ACardMetrics.inset - Space.s)
            .padding(.bottom, Space.xs)
    }

    private var row: some View {
        Group {
            if large {
                VStack(alignment: .leading, spacing: Space.xs) {
                    SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(0.5)])
                    SkeletonText(font: Typo.stat, lines: 1, widths: [.fixed(80)])
                }
            } else {
                HStack(alignment: .center, spacing: Space.m) {
                    SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(0.45)])
                    VStack(alignment: .trailing, spacing: 2) {
                        SkeletonText(font: Typo.stat, lines: 1, widths: [.fixed(36)], trailing: true)
                        SkeletonText(font: Typo.meta, lines: 1, widths: [.fixed(28)], trailing: true)
                    }
                    .frame(width: countWidth)
                }
            }
        }
        .padding(.vertical, Space.m)
        .rowGutter()
    }
}

/// 주제 상세 첫 받기 자리. 위 8에서
/// [카드 1(제목 없음, 안 20): 대표 숫자 figure 1줄(폭 80)(AX는 아래 2에 meta 1줄) + 막대 그래프 자리 160(위 16)]
/// → 16 → [카드 2: 머리(AX는 오른쪽 개수가 제목 아래 줄) + count × FeedRowSkeleton].
struct TopicDetailSkeleton: View {
    private let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    init(count: Int = 4) {
        self.count = count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ACardMetrics.gap) {
            ACard {
                VStack(alignment: .leading, spacing: 0) {
                    SkeletonText(font: Typo.figure, lines: 1, widths: [.fixed(80)])
                    if typeSize.isAccessibilitySize {
                        SkeletonText(font: Typo.meta, lines: 1, widths: [.fraction(0.5)])
                            .padding(.top, 2)
                    }
                    SkeletonBlock(height: TopicBarChart.height)
                        .padding(.top, Space.l)
                }
                .padding(.horizontal, ACardMetrics.inset)
                .padding(.vertical, ACardMetrics.inset - Space.s)
            }
            ACard {
                SkeletonText(font: Typo.sectionTitle, lines: 1, widths: [.fixed(80)])
                    .padding(.horizontal, ACardMetrics.inset)
                    .padding(.top, ACardMetrics.inset - Space.s)
                    .padding(.bottom, Space.xs)
                ForEach(0..<max(count, 0), id: \.self) { i in
                    if i > 0 { Hairline().rowGutter() }
                    FeedRowSkeleton()
                }
            }
        }
        .padding(.top, Space.s)
    }
}
