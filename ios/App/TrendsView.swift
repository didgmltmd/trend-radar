import Charts
import SwiftUI

// 추세 탭과 주제 상세(명세 D-4). 판정은 TopicMath(today − round(average))라 화면의 '평소 N건'과 '+M'이 늘 맞는다.
// 빨강·초록을 쓰지 않는다(늘었음 = accent + arrow.up.right, 그 밖 = ink2).

// MARK: - 추세 탭

struct TrendsView: View {
    var body: some View {
        TabShell(tab: .trends) {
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
                    StatusLine(kind: .feed)
                        .padding(.top, Space.xs)
                        .screenGutter()
                    // 첫 받기의 회색 자리 → 받은 목록은 0.25초 투명도로 바꾼다(D-0-3). 분기마다 한 덩어리라 겹쳐서 바뀐다.
                    ZStack(alignment: .top) {
                        content
                    }
                    .animation(.easeInOut(duration: 0.25), value: model.snapshot.feed != nil)
                }
            }
        }
        .refreshable {
            await model.refresh(force: true, quiet: true)
        }
        .navigationTitle("추세")
        .navigationBarTitleDisplayMode(.large)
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
            // 첫 구역 머리 자리부터 그린다(받은 뒤 줄이 아래로 튀지 않게).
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
        let firstIndex: Int     // 순차 등장용 전체 순번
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
        var result: [TopicGroup] = []
        var index = 0
        let parts: [(String, String, [Topic])] = [
            ("up", "평소보다 늘었어요", up),
            ("flat", "평소와 비슷해요", flat),
            ("down", "평소보다 줄었어요", down),
            ("fresh", "오늘 잡힌 주제", fresh),
        ]
        for part in parts where !part.2.isEmpty {
            result.append(TopicGroup(id: part.0, title: part.1, topics: part.2, firstIndex: index))
            index += part.2.count
        }
        return result
    }

    /// 한 덩어리(VStack)로 돌려줘 상태가 바뀔 때 회색 자리와 겹쳐 투명도로 바뀐다.
    private func topicList(_ topics: [Topic]) -> some View {
        let groups = Self.groups(topics)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.element.id) { groupIndex, group in
                SectionHeader(group.title, trailing: "오늘")
                    .padding(.top, groupIndex == 0 ? Space.l : Space.xxl)
                    .padding(.bottom, Space.s)
                    .screenGutter()
                ForEach(Array(group.topics.enumerated()), id: \.element.id) { i, topic in
                    if i > 0 {
                        Hairline()
                            .screenGutter()
                    }
                    row(topic)
                        .appearIn(group.firstIndex + i)
                }
            }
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

    /// ④ 각주. 기록이 하루뿐이면 위에 "이틀째부터 평소와 비교해요".
    private func footnote(_ topics: [Topic]) -> some View {
        let pastDays = topics.map { TopicMath.pastDays($0) }.max() ?? 0
        let onlyToday = topics.allSatisfy { TopicMath.trend($0) == .noHistory }
        let counted = "GitHub·Hacker News·HF 모델·논문·GeekNews·Lobsters·Product Hunt·공식 발표에서 받은 글 가운데 주제 낱말이 든 수를 세요."
        let text = pastDays > 0
            ? "평소는 앞선 \(pastDays)일 평균을 반올림한 값이에요. " + counted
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
        .padding(.top, Space.xl)
        .padding(.bottom, 48)
        .screenGutter()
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
                // 실제 배치(지표 칸 → 문장 → 막대 그래프 → 목록 머리 → 줄)와 같은 모양의 회색 자리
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

    private var trend: TopicTrend { TopicMath.trend(topic) }

    private var rising: Bool {
        if case .up = trend { return true }
        return false
    }

    /// [25 / 오늘] [21 / 평소] [+4 / 평소보다 많음]. 기록 하루면 첫 칸만.
    private var cells: [StatCell] {
        var result = [StatCell(value: String(topic.today), caption: "오늘", emphasized: false)]
        guard let usual = TopicMath.usual(topic) else { return result }
        switch trend {
        case .noHistory:
            return result
        case .up(let n):
            result.append(StatCell(value: String(usual), caption: "평소", emphasized: false))
            result.append(StatCell(value: "+\(n)", caption: "평소보다 많음", emphasized: true))
        case .flat:
            result.append(StatCell(value: String(usual), caption: "평소", emphasized: false))
            result.append(StatCell(value: "0", caption: "평소와 같음", emphasized: false))
        case .down(let n):
            result.append(StatCell(value: String(usual), caption: "평소", emphasized: false))
            result.append(StatCell(value: "\u{2212}\(n)", caption: "평소보다 적음", emphasized: false))
        }
        return result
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
                LazyVStack(alignment: .leading, spacing: 0) {
                    StatGrid(cells: cells, caption: nil)
                        .padding(.top, Space.s)
                        .screenGutter()

                    Text(TopicMath.detailSentence(topic))
                        .font(Typo.rowSub)
                        .foregroundStyle(rising ? Palette.accent : Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Space.m)
                        .screenGutter()

                    if !topic.series.isEmpty {
                        TopicBarChart(topic: topic)
                            .padding(.top, 20)
                            .screenGutter()
                    }

                    if items.isEmpty {
                        emptyList
                    } else {
                        Text(listHeader(count: items.count))
                            .font(Typo.rowSub)
                            .foregroundStyle(Palette.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 28)
                            .padding(.bottom, Space.xs)
                            .screenGutter()
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                            if i > 0 {
                                Hairline()
                                    .screenGutter()
                            }
                            FeedRowButton(item: item, trailing: .metric, scope: scope)
                        }
                    }
                }
                .padding(.bottom, 48)
            }
        }
    }

    /// "오늘 25건 중 지금 받아 둔 목록에 있는 14개". 목록이 건수보다 많으면 앞부분은 뺀다(서로 다른 기준이라).
    private func listHeader(count: Int) -> String {
        if count <= topic.today {
            return "오늘 \(topic.today)건 중 지금 받아 둔 목록에 있는 \(count)개"
        }
        return "지금 받아 둔 목록에 있는 \(count)개"
    }

    private var emptyList: some View {
        let message: String = topic.today == 0
            ? "오늘은 이 주제로 잡힌 소식이 없어요"
            : "오늘 \(topic.today)건이 잡혔지만 지금 받아 둔 목록에는 없어요"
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
                ForEach(Array(topic.examples.enumerated()), id: \.offset) { _, example in
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        DotBullet(font: Typo.rowSub)
                        Text(example)
                            .font(Typo.rowSub)
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 28)
        .screenGutter()
    }
}

// MARK: - 주제 막대 그래프 (Swift Charts)

/// 높이 160. 오늘 막대 accent, 나머지 accent 35%. 평소 점선(ink3) + 오른쪽 끝 "평소 21". y축 숨김, 0부터.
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
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("평소 \(usualValue)")
                            .font(Typo.fine)
                            .foregroundStyle(Palette.ink3)
                    }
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
