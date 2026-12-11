import Charts
import SwiftUI

// 추세 탭과 주제 상세(개편 v3 명세 4장·I9, 명세 D-4). 판정은 TopicMath(today − round(average))라 화면의 '평소 N건'과
// '+M'이 늘 맞는다. 빨강·초록을 쓰지 않는다(늘었음 = signal + arrow.up.right, 그 밖 = ink2).
// 추세 탭: 스크롤 머리 → 요약 카드(가장 많이 늘어난 주제, 큰 굴러가는 숫자) → 그래프 카드(주제 칩 → 막대 그래프) → 구역 카드.
// 둘 다 허브 화면이라 회색 바탕(grouped) 위 카드(ACard: 모서리 20·안 여백 20, 카드 사이 16)로 짠다. 처음 등장(staggerIn)은 카드 단위다.
// 주제 상세는 같은 숫자를 한 번만 말한다(대표 숫자 줄이 오늘·평소 건수를 말하므로 막대 위 값·지표 칸·문장은 두지 않는다).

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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 그래프 카드에서 고른 주제(nil이면 요약 카드의 주제). 탭을 오가도 남는다(탭 4개를 살려 둠).
    @State private var chartTopicID: String?

    var body: some View {
        ScrollView {
            ReadableColumn {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // 큰 탭 이름(스크롤 머리, 개편 v3)
                    ScrollHeaderTitle()
                    // 카드 밖 글: 카드 바깥 16 + 안 여백 20 = 36(카드 안 글과 세로줄이 맞는다)
                    StatusLine(kind: .feed)
                        .padding(.top, Space.xs)
                        .padding(.horizontal, Space.l + ACardMetrics.inset)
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
                RadarEmpty("주제를 셀 소식이 아직 없어요", action: retryAction, spins: true)
                    .containerRelativeFrame(.vertical) { length, _ in length * 0.7 }
            } else {
                topicList(feed.topics)
            }
        } else if model.loading || !model.refreshedThisLaunch {
            // 받은 화면과 같은 카드 모양 자리(요약 → 그래프 → 주제 줄)
            SkeletonRows(.topicRow, count: 6)
        } else {
            // 원인별 한 문장(소식 탭과 같은 원인 → 같은 말) + 버튼 하나(I14)
            RadarEmpty.feedFailure(model.snapshot.feedFailure, retry: retryAction)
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

    /// 요약 카드의 주제: 평소보다 가장 많이 늘어난 주제(같으면 서버 순서 앞). 늘어난 주제가 없으면 오늘 가장 많이 잡힌 주제.
    private static func leadTopic(_ topics: [Topic]) -> Topic? {
        var best: (topic: Topic, delta: Int)?
        for topic in topics {
            if case .up(let n) = TopicMath.trend(topic), n > (best?.delta ?? 0) {
                best = (topic, n)
            }
        }
        if let best { return best.topic }
        var most: Topic?
        for topic in topics where topic.today > (most?.today ?? -1) {
            most = topic
        }
        return most
    }

    /// 요약 카드 → 그래프 카드 → 구역 카드(구역 하나 = 카드 하나). 카드 사이 16, 첫 카드는 상태 줄 아래 12.
    /// 처음 등장은 카드 하나에 건다(빈 카드가 먼저 보이고 줄이 나중에 떠오르지 않게).
    /// 한 덩어리(VStack)로 돌려줘 상태가 바뀔 때 회색 자리와 겹쳐 투명도로 바뀐다.
    private func topicList(_ topics: [Topic]) -> some View {
        let groups = Self.groups(topics)
        let lead = Self.leadTopic(topics)
        // 그래프 칩 순서: 요약 카드의 주제 → 구역 순서(늘었어요·비슷해요·줄었어요·오늘 잡힌)
        var ordered: [Topic] = lead.map { [$0] } ?? []
        for group in groups {
            ordered += group.topics.filter { $0.id != lead?.id }
        }
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: ACardMetrics.gap) {
                if let lead {
                    TrendSummaryCard(topic: lead, topics: topics) {
                        model.open(.topic(lead.id), origin: origin)
                    }
                    .staggerIn(0)
                }
                if !ordered.isEmpty {
                    chartCard(ordered)
                        .staggerIn(1)
                }
                ForEach(Array(groups.enumerated()), id: \.element.id) { groupIndex, group in
                    ACard(group.title) {
                        ForEach(Array(group.topics.enumerated()), id: \.element.id) { i, topic in
                            if i > 0 {
                                Hairline()
                                    .rowGutter()
                            }
                            row(topic)
                        }
                    }
                    .staggerIn(groupIndex + 2)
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
        .buttonStyle(PressScale(cornerRadius: Radius.tile))
    }

    // MARK: 그래프 카드 (I9)

    /// [머리 "날마다 잡힌 건수" · 오른쪽 "최근 N일"] → 주제 칩(PillSegment .chips, 강조 알약이 미끄러짐)
    /// → 숫자 줄(굴러가는 숫자) → 막대 그래프(처음 보일 때 아래에서 자라고, 칩을 바꾸면 그 주제로 부드럽게 바뀜).
    /// 칩 줄은 VoiceOver에서 조절 요소 하나("그래프로 볼 주제", 값 = 고른 주제, 위아래로 쓸어 바꿈)로 읽힌다.
    private func chartCard(_ ordered: [Topic]) -> some View {
        let ids = ordered.map(\.id)
        let selectedID = chartTopicID.flatMap { id in ids.contains(id) ? id : nil } ?? ids[0]
        let selected = ordered.first(where: { $0.id == selectedID }) ?? ordered[0]
        let names = Dictionary(ordered.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let binding = Binding<String>(
            get: { selectedID },
            set: { chartTopicID = $0 }
        )
        return ACard("날마다 잡힌 건수", trailing: selected.series.isEmpty ? nil : "최근 \(selected.series.count)일") {
            VStack(alignment: .leading, spacing: 0) {
                PillSegment(ids, selection: binding, style: .chips) { names[$0] ?? $0 }
                    .padding(.top, Space.m)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("그래프로 볼 주제")
                    .accessibilityValue(selected.name)
                    .accessibilityAdjustableAction { direction in
                        guard let i = ids.firstIndex(of: selectedID) else { return }
                        switch direction {
                        case .increment:
                            if i + 1 < ids.count { pickChart(ids[i + 1]) }
                        case .decrement:
                            if i > 0 { pickChart(ids[i - 1]) }
                        @unknown default:
                            break
                        }
                    }
                VStack(alignment: .leading, spacing: 0) {
                    TopicFigureLine(topic: selected)
                        .padding(.top, Space.l)
                    if !selected.series.isEmpty {
                        TopicBarChart(topic: selected)
                            .padding(.top, Space.m)
                    }
                }
                .padding(.horizontal, ACardMetrics.inset)
                .padding(.bottom, Space.m)
            }
        }
    }

    private func pickChart(_ id: String) {
        withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
            chartTopicID = id
        }
    }

    /// 각주(마지막 카드 아래, 카드 안 글과 같은 세로줄). 출처 목록은 상태 줄 › 시트가 맡는다.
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
        .padding(.top, Space.l)
        .padding(.bottom, 48)
        .padding(.horizontal, Space.l + ACardMetrics.inset)
    }
}

// MARK: - 요약 카드

/// 추세 탭 맨 위 요약 카드(명세 4장). 늘어난 주제가 있으면 "오늘 가장 많이 늘었어요" + 주제 이름 + 큰 굴러가는 숫자 "+7"(signal)
/// + "건 늘었어요", 없으면 "오늘 가장 많이 잡혔어요" + 오늘 건수. 오른쪽에 그 주제의 스파크라인(처음 보일 때 그려짐).
/// 아래 줄에 늘어난·줄어든 주제 수. 누르면 그 주제의 상세. 모서리 20, 안 여백 20.
private struct TrendSummaryCard: View {
    let topic: Topic
    let topics: [Topic]
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    init(topic: Topic, topics: [Topic], open: @escaping () -> Void) {
        self.topic = topic
        self.topics = topics
        self.open = open
    }

    private var trend: TopicTrend { TopicMath.trend(topic) }

    private var rise: Int? {
        if case .up(let n) = trend { return n }
        return nil
    }

    private var eyebrow: String {
        rise != nil ? "오늘 가장 많이 늘었어요" : "오늘 가장 많이 잡혔어요"
    }

    /// "늘어난 주제 9개 · 줄어든 주제 2개"(0개인 쪽은 뺀다). 둘 다 0이면 "평소와 비슷한 하루예요".
    private var tally: String {
        var up = 0, down = 0
        for t in topics {
            switch TopicMath.trend(t) {
            case .up: up += 1
            case .down: down += 1
            case .flat, .noHistory: break
            }
        }
        var parts: [String] = []
        if up > 0 { parts.append("늘어난 주제 \(up)개") }
        if down > 0 { parts.append("줄어든 주제 \(down)개") }
        return parts.isEmpty ? "평소와 비슷한 하루예요" : parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if rise != nil {
                        Blip(color: Palette.signal, size: 6)
                    }
                    Text(eyebrow)
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.ink3)
                        .lineLimit(1)
                }
                HStack(alignment: .bottom, spacing: Space.m) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(topic.name)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                            if let rise {
                                RollingNumber(value: Double(rise), text: "+\(rise)", font: ATypo.hero, color: Palette.signal)
                                Text("건 늘었어요")
                                    .font(Typo.rowSub.weight(.semibold))
                                    .foregroundStyle(Palette.ink2)
                            } else {
                                RollingNumber(topic.today, font: ATypo.hero)
                                Text("건")
                                    .font(Typo.rowSub.weight(.semibold))
                                    .foregroundStyle(Palette.ink2)
                            }
                        }
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !typeSize.isAccessibilitySize, topic.series.count > 1 {
                        Sparkline(values: topic.series.map { $0.value }, emphasized: true,
                                  color: rise != nil ? Palette.signal : Palette.accent)
                            .frame(width: 96, height: 44)
                            .padding(.bottom, Space.s)
                    }
                }
                .padding(.top, Space.s)
                Hairline()
                    .padding(.top, Space.l)
                HStack(spacing: Space.s) {
                    Text(tally)
                        .font(Typo.rowSub)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(Typo.meta.weight(.semibold))
                        .foregroundStyle(Palette.ink3)
                        .accessibilityHidden(true)
                }
                .padding(.top, Space.m)
            }
            .padding(ACardMetrics.inset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(PressScale(cornerRadius: Radius.card))
        .accessibilityLabel("\(eyebrow), \(topic.name), \(TopicMath.sentence(topic)), 오늘 \(topic.today)건. \(tally)")
        .cardMargin()
    }
}

// MARK: - 숫자 줄 (그래프 카드·주제 상세)

/// 대표 숫자 줄: "22"(figure, 굴러가는 숫자) + "건" fine ink3 · TrendDelta ··· [점선 견본] "평소 19건" meta ink3.
/// 오른쪽 "평소 19건"은 아래 그래프 점선의 범례다. 기록이 하루뿐이면 TrendDelta·평소 대신 "오늘 처음 셌어요".
/// 큰 글씨(AX)에서는 오른쪽 글을 [건수 · TrendDelta] 아래 줄로 내리고 줄바꿈을 허용한다(TopicDetailSkeleton이 같은 줄 수를 둔다).
struct TopicFigureLine: View {
    let topic: Topic
    @Environment(\.dynamicTypeSize) private var typeSize

    init(topic: Topic) {
        self.topic = topic
    }

    private var trend: TopicTrend { TopicMath.trend(topic) }

    private var hasHistory: Bool {
        if case .noHistory = trend { return false }
        return true
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        count
                        delta
                    }
                    trailing
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    count
                    delta
                    Spacer(minLength: Space.s)
                    trailing
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("오늘 \(topic.today)건, " + TopicMath.detailSentence(topic))
    }

    private var count: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            RollingNumber(topic.today, font: Typo.figure)
            Text("건")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
        }
        .lineLimit(1)
        .fixedSize()
    }

    /// 늘고 준 정도(기록이 하루뿐이거나 평소와 비슷하면 없음)
    @ViewBuilder
    private var delta: some View {
        if hasHistory && TrendDelta.shows(trend) {
            TrendDelta(trend)
                .padding(.leading, Space.s)
        }
    }

    /// "평소 19건"(앞에 그래프 평소 선의 견본 점선) / "오늘 처음 셌어요"
    private var trailing: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            if hasHistory, TopicMath.usual(topic) != nil, !topic.series.isEmpty {
                UsualLineSwatch()
            }
            Text(trailingText)
                .font(Typo.meta)
                .foregroundStyle(Palette.ink3)
        }
    }

    private var trailingText: String {
        if hasHistory, let usual = TopicMath.usual(topic) {
            return "평소 \(usual)건"
        }
        return "오늘 처음 셌어요"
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
                RadarEmpty("오늘은 이 주제로 잡힌 소식이 없어요")
            }
        }
        // 직접 만든 접히는 머리(C_PushedHeader): 원형 뒤로 + 스크롤하면 큰 이름이 막대 제목으로 접힘
        .pushedHeader(title: topic?.name ?? "", eyebrow: "주제", background: Palette.grouped)
    }
}

private struct TopicDetailBody: View {
    let topic: Topic
    @EnvironmentObject private var model: AppModel

    /// hot·github·hackernews·hfModels·papers·fresh·releases에서 이 주제가 붙은 것(id 겹침 뺌)
    private var related: [TrendItem] {
        model.snapshot.allItems().filter { $0.topics?.contains(topic.id) == true }
    }

    var body: some View {
        let items = related
        let scope = PagingScope(label: topic.name, ids: items.map { $0.id })
        ScrollView {
            ReadableColumn {
                VStack(alignment: .leading, spacing: ACardMetrics.gap) {
                    PushedLargeTitle(topic.name)
                    // 카드 1(제목 없음, 안 20): 대표 숫자 줄 + 막대 그래프(처음 보일 때 아래에서 자람)
                    ACard {
                        VStack(alignment: .leading, spacing: 0) {
                            TopicFigureLine(topic: topic)
                            if !topic.series.isEmpty {
                                TopicBarChart(topic: topic)
                                    .padding(.top, Space.l)
                            }
                        }
                        .padding(.horizontal, ACardMetrics.inset)
                        .padding(.vertical, ACardMetrics.inset - Space.s)
                    }
                    .staggerIn(0)

                    // 카드 2: 관련 소식(개수는 머리 오른쪽에만). 줄의 screenGutter는 ACard 안에서 20이다.
                    ACard("관련 소식", trailing: items.isEmpty ? nil : "\(items.count)개") {
                        if items.isEmpty {
                            emptyList
                        } else {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                                if i > 0 {
                                    Hairline()
                                        .rowGutter()
                                }
                                FeedRowButton(item: item, trailing: .metric, scope: scope)
                            }
                        }
                    }
                    .staggerIn(1)
                }
                .padding(.top, Space.s)
                .padding(.bottom, 48)
            }
        }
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
        .rowGutter()
    }
}

// MARK: - 주제 막대 그래프 (Swift Charts, I9)

/// 높이 160. 늘어난 주제는 signal(오늘 막대 진하게, 앞날 28%), 그 밖은 accent. 평소 점선(ink3, [4, 3]) — 선 위 이름은 두지 않는다.
/// 이름은 숫자 줄의 범례(UsualLineSwatch + "평소 N건")가 맡는다. y축 숨김, 0부터(위 여유 15%).
/// 처음 보일 때 막대가 0에서 자라난다(Motion.drawSeconds, 스파크라인이 그려지는 시간과 같음). 주제가 바뀌면 막대 높이가
/// 그 주제로 미끄러지듯 바뀐다(Motion.slide). 움직임 줄이기면 자라지 않고 바로 보이며, 주제가 바뀔 때는 짧은 페이드.
/// x축은 "12/3" … "오늘"(점이 7개를 넘으면 2~3칸마다). 축 글자만 accessibility2까지 키운다.
struct TopicBarChart: View {
    static let height: CGFloat = 160

    private let topic: Topic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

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

    private var tint: Color {
        if case .up = TopicMath.trend(topic) { return Palette.signal }
        return Palette.accent
    }

    /// y축 위 끝: 막대·평소 선 중 큰 값 + 15%(오늘 막대가 카드 머리에 붙지 않게). 0이면 1.
    private func yTop(_ data: [Bar], _ usual: Int?) -> Double {
        let top = max(data.map(\.value).max() ?? 0, usual ?? 0)
        return max(Double(top) * 1.15, 1)
    }

    /// x축에 이름을 붙일 막대(7개 이하면 모두, 넘으면 2~3칸마다 + 오늘)
    private static func axisLabels(_ bars: [Bar]) -> [String] {
        guard bars.count > 7 else { return bars.map { $0.label } }
        let step = bars.count > 10 ? 3 : 2
        let lastIndex = bars.count - 1
        return bars.filter { ($0.id % step == lastIndex % step) || $0.id == lastIndex }.map { $0.label }
    }

    var body: some View {
        ZStack {
            chart
                // 움직임 줄이기면 주제가 바뀔 때 그래프를 갈아 끼워 짧은 페이드로 바꾼다(막대가 미끄러지지 않게)
                .id(reduceMotion ? topic.id : "chart")
                .transition(.opacity)
        }
        .animation(reduceMotion ? Motion.fade : Motion.slide, value: topic.id)
        .frame(height: Self.height)
        .onAppear {
            guard !grown else { return }
            if reduceMotion {
                grown = true
            } else {
                withAnimation(.easeOut(duration: Motion.drawSeconds)) {
                    grown = true
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary(usual))
    }

    private var chart: some View {
        let data = bars
        let usualValue = usual
        let labels = Self.axisLabels(data)
        let color = tint
        return Chart {
            ForEach(data) { bar in
                BarMark(x: .value("날짜", bar.label),
                        y: .value("건수", grown ? Double(bar.value) : 0))
                    .foregroundStyle(bar.isToday ? color : color.opacity(0.28))
                    .cornerRadius(5)
            }
            if let usualValue {
                RuleMark(y: .value("평소", Double(usualValue)))
                    .foregroundStyle(Palette.ink3)
                    .lineStyle(UsualLineSwatch.stroke)
                    .opacity(grown ? 1 : 0)
            }
        }
        .chartYScale(domain: 0...yTop(data, usualValue))
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: labels) { _ in
                AxisValueLabel()
            }
        }
        .chartLegend(.hidden)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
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
