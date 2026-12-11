import Charts
import SwiftUI

// 추세 탭과 주제 상세(명세 D-4, 가독성 명세 3-7·3-8). 판정은 TopicMath(today − round(average))라 화면의 '평소 N건'과
// '+M'이 늘 맞는다. 빨강·초록을 쓰지 않는다(늘었음 = accent + arrow.up.right, 그 밖 = ink2).
// 둘 다 허브 화면이라 회색 바탕(grouped) 위 흰 카드(SectionCard)로 짠다. 순차 등장(appearIn)은 카드 단위다.
// 같은 숫자는 한 화면에 한 번만 말한다(주제 상세: 대표 숫자 줄이 오늘·평소 건수를 말하므로 막대 위 값·지표 칸·문장은 두지 않는다).

// MARK: - 추세 탭

struct TrendsView: View {
    var body: some View {
        TabShell(tab: .trends, grouped: true) {
            TrendsListContent()
        }
    }
}

private struct TrendsListContent: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.navOrigin) private var origin

    var body: some View {
        ScrollView {
            ReadableColumn {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // 큰 탭 이름(스크롤 머리, 개편 v3)
                    ScrollHeaderTitle()
                    // 카드 밖 글은 cardGutter(32): 카드 안 글과 세로줄이 맞는다
                    StatusLine(kind: .feed)
                        .padding(.top, Space.xs)
                        .cardGutter()
                    // 첫 받기의 회색 자리 → 받은 목록은 0.25초 투명도로 바꾼다(D-0-3). 분기마다 한 덩어리라 겹쳐서 바뀐다.
                    ZStack(alignment: .top) {
                        content
                    }
                    .animation(.easeInOut(duration: 0.25), value: model.snapshot.feed != nil)
                }
            }
        }
        .scrollHeaderSource()
        .headerRefreshable {
            await model.refresh(force: true, quiet: true)
        }
        .tabRootTitle("추세")
    }

    // MARK: 상태별

    @ViewBuilder
    private var content: some View {
        if let feed = model.snapshot.feed {
            if feed.topics.isEmpty {
                EmptyState(title: "주제를 셀 소식이 아직 없어요", action: retryAction)
                    .containerRelativeFrame(.vertical) { length, _ in length * 0.7 }
            } else {
                topicList(feed.topics)
            }
        } else if model.loading || !model.refreshedThisLaunch {
            // 첫 카드 자리부터 같은 치수로 그린다(상태 줄 아래 12, 카드 머리 + 줄. 받은 뒤 줄이 아래로 튀지 않게).
            SkeletonRows(.topicRow, count: 6)
        } else {
            // 원인별 문장은 소식 탭과 같은 도우미에서(D-7 화면마다 같은 말)
            EmptyState.feedFailure(model.snapshot.feedFailure, retry: retryAction)
                .containerRelativeFrame(.vertical) { length, _ in length * 0.7 }
        }
    }

    private var retryAction: EmptyAction {
        EmptyAction(title: "다시 받기", run: {
            Task { await model.refresh(force: true) }
        })
    }

    // MARK: 구역

    private struct TopicGroup: Identifiable {
        let id: String
        let title: String
        let topics: [Topic]
    }

    /// 늘었어요 / 비슷해요 / 줄었어요(빈 구역은 숨김). 기록이 하루뿐인 주제는 "오늘 잡힌 주제".
    /// 구역 안 순서는 서버 순서.
    private static func groups(_ topics: [Topic]) -> [TopicGroup] {
        var up: [Topic] = []
        var flat: [Topic] = []
        var down: [Topic] = []
        var fresh: [Topic] = []
        for topic in topics {
            switch TopicMath.trend(topic) {
            case .up: up.append(topic)
            case .flat: flat.append(topic)
            case .down: down.append(topic)
            case .noHistory: fresh.append(topic)
            }
        }
        let parts: [(String, String, [Topic])] = [
            ("up", "평소보다 늘었어요", up),
            ("flat", "평소와 비슷해요", flat),
            ("down", "평소보다 줄었어요", down),
            ("fresh", "오늘 잡힌 주제", fresh),
        ]
        return parts.filter { !$0.2.isEmpty }.map { TopicGroup(id: $0.0, title: $0.1, topics: $0.2) }
    }

    /// 구역 하나 = 카드 하나(머리는 구역 이름만, 예: "평소보다 늘었어요"). 첫 카드는 상태 줄 아래 12, 카드 사이 12.
    /// 한 덩어리(VStack)로 돌려줘 상태가 바뀔 때 회색 자리와 겹쳐 투명도로 바뀐다.
    private func topicList(_ topics: [Topic]) -> some View {
        let groups = Self.groups(topics)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { groupIndex, group in
                    SectionCard(group.title) {
                        ForEach(Array(group.topics.enumerated()), id: \.element.id) { i, topic in
                            if i > 0 {
                                Hairline()
                                    .screenGutter()
                            }
                            row(topic)
                        }
                    }
                    // 카드 하나를 한 덩어리로 등장시킨다(빈 카드가 먼저 보이고 줄이 나중에 떠오르지 않게)
                    .appearIn(groupIndex)
                }
            }
            .padding(.top, Space.m)
            footnote(topics)
        }
    }

    private func row(_ topic: Topic) -> some View {
        let route = Route.topic(topic.id)
        return Button {
            model.open(route, origin: origin)
        } label: {
            TopicRow(topic: topic, isSelected: model.isSelected(route, in: .trends))
        }
        .buttonStyle(RowPressStyle())
    }

    /// ④ 각주(마지막 카드 아래, cardGutter). 출처 목록은 상태 줄 › 시트가 맡는다.
    /// 기록이 하루뿐이면 위에 "이틀째부터 평소와 비교해요".
    private func footnote(_ topics: [Topic]) -> some View {
        let pastDays = topics.map { TopicMath.pastDays($0) }.max() ?? 0
        let onlyToday = topics.allSatisfy { TopicMath.trend($0) == .noHistory }
        let counted = "건수는 받은 글 가운데 주제 낱말이 든 글 수예요."
        let text = pastDays > 0
            ? "평소는 앞선 \(pastDays)일 평균이에요. " + counted
            : counted
        return VStack(alignment: .leading, spacing: Space.s) {
            if onlyToday {
                Text("이틀째부터 평소와 비교해요")
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink2)
            }
            Text(text)
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.m)
        .padding(.bottom, 48)
        .cardGutter()
    }
}

// MARK: - 주제 상세

struct TopicDetailView: View {
    @EnvironmentObject private var model: AppModel
    private let topicID: String

    init(topicID: String) {
        self.topicID = topicID
    }

    private var topic: Topic? {
        model.snapshot.feed?.topics.first(where: { $0.id == topicID })
    }

    var body: some View {
        Group {
            if let topic {
                TopicDetailBody(topic: topic)
            } else if model.snapshot.feed == nil, model.loading || !model.refreshedThisLaunch {
                // 실제 배치([카드: 대표 숫자 + 막대 그래프] → [카드: 관련 소식 머리 + 줄])와 같은 치수의 회색 자리
                ScrollView {
                    ReadableColumn {
                        SkeletonRows(.topicDetail, count: 4)
                    }
                }
            } else {
                EmptyState(title: "오늘은 이 주제로 잡힌 소식이 없어요")
            }
        }
        .navigationTitle(topic?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct TopicDetailBody: View {
    let topic: Topic
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize

    private var trend: TopicTrend { TopicMath.trend(topic) }

    private var hasHistory: Bool {
        if case .noHistory = trend { return false }
        return true
    }

    /// hot·github·hackernews·hfModels·papers·fresh·releases에서 이 주제가 붙은 것(id 겹침 뺌)
    private var related: [TrendItem] {
        model.snapshot.allItems().filter { $0.topics?.contains(topic.id) == true }
    }

    var body: some View {
        let items = related
        let scope = PagingScope(label: topic.name, ids: items.map { $0.id })
        ScrollView {
            ReadableColumn {
                VStack(alignment: .leading, spacing: Space.m) {
                    // 카드 1(제목 없음, 안쪽 16): 대표 숫자 줄 + 막대 그래프
                    SectionCard {
                        VStack(alignment: .leading, spacing: 0) {
                            figureLine
                            if !topic.series.isEmpty {
                                TopicBarChart(topic: topic)
                                    .padding(.top, Space.l)
                            }
                        }
                        .padding(.horizontal, Space.l)
                        .padding(.vertical, Space.m)
                    }
                    .appearIn(0)

                    // 카드 2: 관련 소식(개수는 머리 오른쪽에만)
                    SectionCard("관련 소식", trailing: items.isEmpty ? nil : "\(items.count)개") {
                        if items.isEmpty {
                            emptyList
                        } else {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                                if i > 0 {
                                    Hairline()
                                        .screenGutter()
                                }
                                FeedRowButton(item: item, trailing: .metric, scope: scope)
                            }
                        }
                    }
                    .appearIn(1)
                }
                .padding(.top, Space.s)
                .padding(.bottom, 48)
            }
        }
    }

    /// 대표 숫자 줄: "22" figure ink + "건" fine ink3 · DeltaLabel ··· [점선 견본] "평소 19건" meta ink3.
    /// 오른쪽 "평소 19건"은 아래 그래프 점선의 범례다(견본 점선은 그래프 평소 선과 같은 ink3·[4, 3] 점선).
    /// 기록이 하루뿐이면 DeltaLabel·평소 대신 "오늘 처음 셌어요"(meta ink3). 높이는 figure 한 줄로 같다.
    /// 큰 글씨(AX)에서는 건수·DeltaLabel이 줄 폭을 거의 다 써 오른쪽 글이 잘리므로, 그 글을 [건수 · DeltaLabel] 아래
    /// 줄로 내리고 줄바꿈을 허용한다(QASection.titleRow와 같은 규칙, TopicDetailSkeleton이 같은 줄 수를 둔다).
    /// 평소 건수를 화면에서 말하는 곳은 이 글 하나뿐이다.
    @ViewBuilder
    private var figureLine: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    figureCount
                    figureDelta
                }
                figureTrailing
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenFigure)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                figureCount
                figureDelta
                Spacer(minLength: Space.s)
                figureTrailing
                    .lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenFigure)
        }
    }

    /// "22" figure ink + "건" fine ink3(한 덩어리, 줄이지 않음)
    private var figureCount: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(String(topic.today))
                .font(Typo.figure)
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText(value: Double(topic.today)))
            Text("건")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
        }
        .lineLimit(1)
        .fixedSize()
    }

    /// 늘고 준 정도(기록이 하루뿐이거나 평소와 비슷하면 없음. 비슷함은 오른쪽 "평소 N건"과 건수가 이미 말한다)
    @ViewBuilder
    private var figureDelta: some View {
        if hasHistory && DeltaLabel.shows(trend) {
            DeltaLabel(trend)
                .padding(.leading, Space.xs)
        }
    }

    /// "평소 19건"(앞에 그래프 평소 선의 견본 점선) / "오늘 처음 셌어요"(meta ink3). 견본은 그래프에 평소 선이 있을 때만 둔다.
    private var figureTrailing: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            if showsUsualLegend {
                UsualLineSwatch()
            }
            Text(trailingText)
                .font(Typo.meta)
                .foregroundStyle(Palette.ink3)
        }
    }

    /// 그래프가 평소 선을 긋는지(TopicBarChart.usual과 같은 조건: 기록 이틀 이상 + 평균 있음 + 그래프 있음)
    private var showsUsualLegend: Bool {
        hasHistory && TopicMath.usual(topic) != nil && !topic.series.isEmpty
    }

    /// "평소 19건" / "오늘 처음 셌어요"
    private var trailingText: String {
        if hasHistory, let usual = TopicMath.usual(topic) {
            return "평소 \(usual)건"
        }
        return "오늘 처음 셌어요"
    }

    /// VoiceOver: "오늘 22건, 평소 19건보다 3건 많아요"(DeltaLabel은 장식이라 숨김, 문장으로 읽는다)
    private var spokenFigure: String {
        "오늘 \(topic.today)건, " + TopicMath.detailSentence(topic)
    }

    /// 관련 소식이 없을 때 카드 2 안. 오늘 잡힌 예(서버가 준 제목)는 점 목록으로 그대로 보인다.
    private var emptyList: some View {
        let message: String = topic.today == 0
            ? "오늘은 이 주제로 잡힌 소식이 없어요"
            : "오늘 \(topic.today)건이 잡혔지만 지금 앱 목록에는 없어요"
        return VStack(alignment: .leading, spacing: Space.s) {
            Text(message)
                .font(Typo.rowSub)
                .foregroundStyle(Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
            if !topic.examples.isEmpty {
                Text("오늘 잡힌 예")
                    .font(Typo.qaLabel)
                    .foregroundStyle(Palette.ink2)
                    .padding(.top, Space.m)
                SentenceStack(topic.examples, style: .bullets, font: Typo.rowSub, tone: Palette.ink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Space.m)
        .screenGutter()
    }
}

// MARK: - 주제 막대 그래프 (Swift Charts)

/// 높이 160. 오늘 막대 accent, 나머지 accent 35%. 평소 점선(ink3, [4, 3]) — 선 위 이름은 두지 않는다(오늘 막대와 겹침).
/// 이름은 대표 숫자 줄의 범례(UsualLineSwatch + "평소 N건")가 맡는다. y축 숨김, 0부터.
/// 막대 위 값 표시는 두지 않는다: 바로 위 대표 숫자 줄이 오늘 건수와 평소 건수를 이미 말한다(같은 숫자 두 번 금지).
/// x축은 "12/3" … "오늘"(점이 7개를 넘으면 2~3칸마다). 축 글자만 accessibility2까지 키운다.
struct TopicBarChart: View {
    private let topic: Topic

    init(topic: Topic) {
        self.topic = topic
    }

    private struct Bar: Identifiable {
        let id: Int
        let label: String
        let value: Int
        let isToday: Bool
    }

    private var bars: [Bar] {
        let last = topic.series.count - 1
        var result: [Bar] = []
        for (i, point) in topic.series.enumerated() {
            result.append(Bar(id: i, label: i == last ? "오늘" : Self.shortDate(point.date),
                              value: point.value, isToday: i == last))
        }
        return result
    }

    /// 기록이 이틀 이상일 때만 평소 선을 긋는다
    private var usual: Int? {
        if case .noHistory = TopicMath.trend(topic) { return nil }
        return TopicMath.usual(topic)
    }

    /// x축에 이름을 붙일 막대(7개 이하면 모두, 넘으면 2~3칸마다 + 오늘)
    private static func axisLabels(_ bars: [Bar]) -> [String] {
        guard bars.count > 7 else { return bars.map { $0.label } }
        let step = bars.count > 10 ? 3 : 2
        let lastIndex = bars.count - 1
        return bars.filter { ($0.id % step == lastIndex % step) || $0.id == lastIndex }.map { $0.label }
    }

    var body: some View {
        let data = bars
        let usualValue = usual
        let labels = Self.axisLabels(data)
        Chart {
            ForEach(data) { bar in
                BarMark(x: .value("날짜", bar.label),
                        y: .value("건수", bar.value))
                    .foregroundStyle(bar.isToday ? Palette.accent : Palette.accent.opacity(0.35))
                    .cornerRadius(4)
            }
            if let usualValue {
                RuleMark(y: .value("평소", usualValue))
                    .foregroundStyle(Palette.ink3)
                    .lineStyle(UsualLineSwatch.stroke)
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: labels) { _ in
                AxisValueLabel()
            }
        }
        .chartLegend(.hidden)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary(usualValue))
    }

    /// "최근 5일 건수, 오늘 25건, 평소 21건"
    private func summary(_ usual: Int?) -> String {
        var text = "최근 \(topic.series.count)일 건수, 오늘 \(topic.today)건"
        if let usual { text += ", 평소 \(usual)건" }
        return text
    }

    /// "2026-12-03" → "12/3"
    private static func shortDate(_ day: String) -> String {
        let parts = day.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let date = Int(parts[2]) else { return day }
        return "\(month)/\(date)"
    }
}

/// 평소 선 견본(주제 상세 대표 숫자 줄의 "평소 N건" 앞). 그래프 평소 선과 같은 점선을 가로 18(4·3·4·3·4)로 그린다.
/// 투명 글자(meta)로 줄 높이와 기준선을 가져 HStack(alignment: .firstTextBaseline)에 그대로 둔다(DotBullet과 같은 방식).
/// 장식이라 VoiceOver에서 숨긴다(대표 숫자 줄·그래프 라벨이 "평소 N건"을 읽는다).
private struct UsualLineSwatch: View {
    /// 그래프 평소 선과 견본이 함께 쓰는 선 모양
    static let stroke = StrokeStyle(lineWidth: 1, dash: [4, 3])

    var body: some View {
        Text(" ")
            .font(Typo.meta)
            .frame(width: 18)
            .hidden()
            .overlay {
                SwatchLine()
                    .stroke(Palette.ink3, style: Self.stroke)
                    .frame(height: 1)
            }
            .accessibilityHidden(true)
    }

    private struct SwatchLine: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}
