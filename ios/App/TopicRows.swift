import SwiftUI

// 추세 줄(명세 D-4 ③ TopicRow·Sparkline)과 받는 중 자리(TopicSkeleton·TopicDetailSkeleton).
// Rows.swift에서 옮겼다(가독성 명세 2-6). 이후 추세 묶음(T)이 고친다.
// 모든 줄은 좌우 여백(screenGutter)을 스스로 넣고, 고른 줄·누른 줄 바탕은 모서리 12·좌우 8 들임이다.
// 화면은 줄을 가장자리까지 붙여 두고 줄 사이에 Hairline().screenGutter()를 둔다.
// 줄 높이는 글 길이를 따른다(lineLimit(n), 빈 줄을 예약하지 않음). 위아래 안쪽 여백은 줄마다 같다.
// 받는 중 자리(스켈레톤)는 줄과 같은 파일에 둔다. 줄 모양을 바꾸면 스켈레톤도 같은 글자 스타일·줄 수·안쪽 여백으로 맞춘다.

// MARK: - TopicRow

/// 추세 줄(가독성 명세 3-7): 증권 시세표처럼 왼쪽 이름 rowMain 1줄 · 가운데 Sparkline 72×28 ·
/// 오른쪽 칸(폭 64, @ScaledMetric .title3)에 "22" stat + "건" fine 그 아래 DeltaLabel(오른쪽 정렬, 비슷함이면 보이지 않고 자리만 지킴).
/// 위아래 12, 최소 높이 없음(줄 약 69). "평소보다 N건 많아요" 문장은 화면에 두지 않는다(구역 제목이 이미 말함, VoiceOver만 읽음).
/// 큰 글씨(AX)는 그래프를 숨기고 이름(2줄까지, 짧으면 1줄) 아래에 건수 + DeltaLabel 한 줄(비슷함이면 건수만).
/// 받는 중 자리(TopicSkeleton)가 같은 글자 스타일·줄 수·안쪽 여백을 쓴다.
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
            .screenGutter()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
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
                    if DeltaLabel.shows(trend) {
                        DeltaLabel(trend)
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
                    Sparkline(values: topic.series.map { $0.value }, emphasized: rising)
                        .frame(width: 72, height: 28)
                }
                VStack(alignment: .trailing, spacing: 2) {
                    count
                    DeltaLabel(trend)
                }
                .frame(width: countWidth, alignment: .trailing)
            }
        }
    }

    /// "로컬·오픈 모델, 평소보다 4건 많아요, 오늘 25건, 평소 21건"(D-10 그래프 요약과 같은 정보). 기록이 하루뿐이면 평소는 뺀다.
    private var accessibilityText: String {
        var text = "\(topic.name), \(TopicMath.sentence(topic)), 오늘 \(topic.today)건"
        if hasHistory, let usual = TopicMath.usual(topic) {
            text += ", 평소 \(usual)건"
        }
        return text
    }

    /// "22" stat ink + "건" fine ink3(숫자 3단의 stat: 줄 오른쪽 큰 숫자)
    private var count: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(String(topic.today))
                .font(Typo.stat)
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText(value: Double(topic.today)))
            Text("건")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: - Sparkline

/// 작은 그래프(D-4). 세로 눈금은 줄마다 0…그 줄 최댓값. 선 1.5pt(늘었음 accent, 그 밖 ink3), 마지막 점 4pt, 면 채움 없음.
/// 점 1개면 가운데 짧은 선. 장식이라 VoiceOver에서 숨기고 줄 라벨이 대신 읽는다.
struct Sparkline: View {
    private let values: [Int]
    private let emphasized: Bool

    init(values: [Int], emphasized: Bool) {
        self.values = values
        self.emphasized = emphasized
    }

    var body: some View {
        let color = emphasized ? Palette.accent : Palette.ink3
        ZStack {
            SparkShape(values: values, part: .line)
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            SparkShape(values: values, part: .dot)
                .fill(color)
        }
        .accessibilityHidden(true)
    }
}

private struct SparkShape: Shape {
    enum Part {
        case line, dot
    }

    let values: [Int]
    let part: Part

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !values.isEmpty else { return path }
        let area = rect.insetBy(dx: 2, dy: 2)
        let top = max(values.max() ?? 0, 0)

        func y(_ value: Int) -> CGFloat {
            guard top > 0 else { return area.maxY }
            return area.maxY - area.height * CGFloat(max(value, 0)) / CGFloat(top)
        }

        var points: [CGPoint] = []
        if values.count == 1 {
            let py = y(values[0])
            points = [CGPoint(x: area.midX - 6, y: py), CGPoint(x: area.midX + 6, y: py)]
        } else {
            let step = area.width / CGFloat(values.count - 1)
            for (i, value) in values.enumerated() {
                points.append(CGPoint(x: area.minX + step * CGFloat(i), y: y(value)))
            }
        }

        switch part {
        case .line:
            path.addLines(points)
        case .dot:
            if let last = points.last {
                path.addEllipse(in: CGRect(x: last.x - 2, y: last.y - 2, width: 4, height: 4))
            }
        }
        return path
    }
}

// MARK: - 스켈레톤

/// 추세 탭 첫 받기 자리(가독성 명세 2-3). 상태 줄 아래 12에서 [카드: 머리(제목만) + count × 줄].
/// 줄 = 이름 rowMain 1줄(폭 45%) | 오른쪽 폭 64(@ScaledMetric .title3)에 stat 1줄 + meta 1줄, 위아래 12, 최소 높이 없음.
/// 큰 글씨(AX)는 이름 1줄(주제 이름은 대개 짧다) 아래 건수 줄(그래프 없음).
struct TopicSkeleton: View {
    private let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var countWidth: CGFloat = 64

    init(count: Int = 6) {
        self.count = count
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        SectionCard {
            SkeletonCardHeader(width: 120)
            ForEach(0..<max(count, 0), id: \.self) { i in
                if i > 0 { Hairline().screenGutter() }
                row
            }
        }
        .padding(.top, Space.m)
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
        .screenGutter()
    }
}

/// 주제 상세 첫 받기 자리(가독성 명세 2-3). 위 8에서
/// [카드 1(제목 없음, 안쪽 16): 대표 숫자 figure 1줄(폭 80)(AX는 아래 2에 meta 1줄) + 막대 그래프 자리 160(위 16)]
/// → 12 → [카드 2: 머리(AX는 오른쪽 개수가 제목 아래 줄) + count × FeedRowSkeleton].
struct TopicDetailSkeleton: View {
    private let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    init(count: Int = 4) {
        self.count = count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionCard {
                VStack(alignment: .leading, spacing: 0) {
                    SkeletonText(font: Typo.figure, lines: 1, widths: [.fixed(80)])
                    if typeSize.isAccessibilitySize {
                        // 받은 화면의 AX 대표 숫자 줄: "평소 19건"이 건수 아래 줄(TopicDetailBody.figureLine)
                        SkeletonText(font: Typo.meta, lines: 1, widths: [.fraction(0.5)])
                            .padding(.top, 2)
                    }
                    SkeletonBlock(height: 160)
                        .padding(.top, Space.l)
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.m)
            }
            SectionCard {
                SkeletonCardHeader(width: 80, trailing: true)
                ForEach(0..<max(count, 0), id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    FeedRowSkeleton()
                }
            }
        }
        .padding(.top, Space.s)
    }
}
