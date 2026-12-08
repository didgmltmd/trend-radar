import SwiftUI

// 화면 공통 조각(명세 D-0, H-4). 색·글자·간격은 모두 Shared/Tokens.swift의 토큰만 쓴다.
// 문구는 명세 D-7 표에서만 가져온다.

// MARK: - 상태 줄 (D-0-2, C-4)

enum StatusLineKind {
    case feed, briefing, x
}

/// 큰 제목 바로 아래 1줄(높이 20 고정). 앞 기호 + 문장 + 갈매기. 누르면 출처 상태 시트, 실패면 끝에 '다시 받기'.
/// feed = 소식·추세 탭(C-4 신선도), briefing = 브리핑 탭 날짜 줄(D-1 ①),
/// x = 소식 탭 X 구간(X 소식의 모은 시각·받기 실패). X는 출처 상태 시트에 없어 누를 수 없고 갈매기도 없다.
struct StatusLine: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 20
    @ScaledMetric(relativeTo: .footnote) private var iconSize: CGFloat = 14
    private let kind: StatusLineKind

    init(kind: StatusLineKind) {
        self.kind = kind
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            line(state(now: context.date))
        }
        .frame(height: height)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 보이는 높이(20)는 그대로 두고 누르는 영역만 위아래로 넓힌다(C-3 최소 44).
    /// 아래는 소식 탭 고정 머리(구간 Picker) 위 여백 8 안에서만 넓혀 Picker와 겹치지 않게 한다.
    private static let hitInsets = EdgeInsets(top: 16, leading: 0, bottom: 8, trailing: 0)

    private func state(now: Date) -> StatusLineState {
        switch kind {
        case .feed:
            return StatusLineState.feed(snapshot: model.snapshot, loading: model.loading, loadStep: model.loadStep,
                                        now: now)
        case .briefing:
            return StatusLineState.briefing(snapshot: model.snapshot, loading: model.loading, now: now)
        case .x:
            // 받은 것이 없고 이번 실행에서 아직 받지 않았으면 곧 받으므로 대기 글을 먼저 보인다(빈 줄 → 글로 튀지 않게).
            let waiting = model.xLoading || (!model.xRefreshedThisLaunch && model.xSnapshot.feed == nil)
            return StatusLineState.x(model.xSnapshot, loading: waiting, now: now)
        }
    }

    @ViewBuilder
    private func line(_ state: StatusLineState) -> some View {
        if state.isBlank {
            // 보일 말이 없을 때(X를 한 번도 받지 못함: 목록 자리의 빈 화면이 한 문장과 행동을 맡음). 자리만 지킨다.
            Color.clear
                .accessibilityHidden(true)
        } else {
            filledLine(state)
        }
    }

    private func filledLine(_ state: StatusLineState) -> some View {
        HStack(spacing: 6) {
            if state.opensSources {
                Button {
                    model.showSources()
                } label: {
                    lineBody(state)
                }
                .buttonStyle(.plain)
            } else {
                lineBody(state)
                    .accessibilityElement(children: .combine)
            }

            if state.retry {
                Button {
                    retry()
                } label: {
                    Text("다시 받기")
                        .font(Typo.meta.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .lineLimit(1)
                        .frame(maxHeight: .infinity)
                        .hitArea(Self.hitInsets)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .animation(Motion.swap, value: state.main)
    }

    /// 앞 기호 + 문장(넘치면 짧은 문장) + (누를 수 있으면) 갈매기
    private func lineBody(_ state: StatusLineState) -> some View {
        HStack(spacing: 6) {
            leadingIcon(state)
            ViewThatFits(in: .horizontal) {
                sentence(state.main, suffix: state.suffix, state: state)
                sentence(state.main, suffix: nil, state: state)
                sentence(state.short, suffix: nil, state: state)
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .hitArea(Self.hitInsets)
    }

    private func retry() {
        switch kind {
        case .x:
            Task { await model.refreshX() }
        case .feed, .briefing:
            Task { await model.refresh(force: true) }
        }
    }

    /// 앞 기호는 하나만 둔다: 받는 중이면 레이더 쓸기, 상태 기호(clock·exclamationmark.circle·wifi.slash)가 있으면
    /// 그 기호(C-4 색), 그 밖에는 정지 브랜드 기호(C-7 3번). 기호마다 같은 크기라 문장 시작점이 흔들리지 않는다.
    @ViewBuilder
    private func leadingIcon(_ state: StatusLineState) -> some View {
        if state.loading {
            RadarSweep(size: iconSize)
        } else if let symbol = state.symbol {
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
                .foregroundStyle(state.tone.color)
                .accessibilityHidden(true)
        } else {
            Image(systemName: "dot.radiowaves.left.and.right")
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
        }
    }

    /// 문장 + (덧붙임) + 갈매기. Text + Text 대신 HStack으로 둔다.
    private func sentence(_ text: String, suffix: String?, state: StatusLineState) -> some View {
        HStack(spacing: 0) {
            Text(text)
                .foregroundStyle(state.tone.color)
                .lineLimit(1)
            if let suffix {
                Text(suffix)
                    .foregroundStyle(state.suffixTone.color)
                    .lineLimit(1)
            }
            if state.opensSources {
                Image(systemName: "chevron.right")
                    .foregroundStyle(Palette.ink3)
                    .padding(.leading, Space.xs)
                    .accessibilityHidden(true)
            }
        }
        .font(Typo.meta)
    }
}

/// 상태 줄 한 장면(순수 값).
private struct StatusLineState {
    enum Tone {
        case ink2, ink3, warning

        var color: Color {
            switch self {
            case .ink2: return Palette.ink2
            case .ink3: return Palette.ink3
            case .warning: return Palette.warning
            }
        }
    }

    var main: String
    var suffix: String?
    var short: String
    var tone: Tone
    var suffixTone: Tone
    var symbol: String?
    var loading: Bool
    var retry: Bool
    /// 누르면 출처 상태 시트(갈매기 표시). X 줄은 시트에 X가 없어 false.
    var opensSources: Bool = true

    /// 보일 말이 없음(자리만 지킴)
    var isBlank: Bool {
        main.isEmpty && !loading && !retry && !opensSources
    }

    /// loading = AppModel.loading(자동 새로고침 중), loadStep = AppModel.loadStep(첫 받기 단계)
    static func feed(snapshot: Snapshot, loading: Bool, loadStep: FeedPart?, now: Date) -> StatusLineState {
        // 첫 받기(캐시 없음): 단계 글 "소식 받는 중" → "설명 붙이는 중"
        if loading, snapshot.feed == nil {
            let step = loadStep == .explain ? "설명 붙이는 중" : "소식 받는 중"
            return StatusLineState(main: step, suffix: nil, short: step, tone: .ink3, suffixTone: .ink3,
                                   symbol: nil, loading: true, retry: false)
        }
        let freshness = Freshness(snapshot: snapshot, loading: loading, now: now)
        var tone: Tone = .ink3
        var retry = false
        var isLoading = false
        var hasData = true
        switch freshness {
        case .loading:
            isLoading = true
            hasData = false
        case .fresh:
            tone = .ink3
        case .aging:
            tone = .ink2
        case .stale:
            tone = .warning
        case .failed:
            tone = .warning
            retry = true
        case .none:
            hasData = false
        }
        // 덧붙임: sources[].ok == false가 있으면 " · 2곳은 받지 못했어요"(뒤 토막만 warning)
        var suffix: String?
        let failedSources = snapshot.feed?.sources.filter { !$0.ok }.count ?? 0
        if failedSources > 0, hasData {
            suffix = " · \(failedSources)곳은 받지 못했어요"
        }
        return StatusLineState(main: freshness.text(now: now), suffix: suffix, short: freshness.shortText(now: now),
                               tone: tone, suffixTone: .warning, symbol: freshness.symbol,
                               loading: isLoading, retry: retry)
    }

    static func briefing(snapshot: Snapshot, loading: Bool, now: Date) -> StatusLineState {
        guard let briefing = snapshot.briefing else {
            let text = loading ? "아침 브리핑을 받는 중이에요" : ""
            return StatusLineState(main: text, suffix: nil, short: text, tone: .ink3, suffixTone: .ink3,
                                   symbol: nil, loading: loading, retry: false)
        }
        if snapshot.briefingFailure != nil, !loading {
            let text = "브리핑을 새로 받지 못했어요"
            return StatusLineState(main: text, suffix: nil, short: text, tone: .warning, suffixTone: .warning,
                                   symbol: "exclamationmark.circle", loading: false, retry: true)
        }
        // 지난 브리핑은 정상 상태(중립색 ink3 + clock). 경고색은 받기 실패에만.
        switch TimeText.dayLabel(briefing.date, now: now) {
        case .today:
            let text = TimeText.longDay(briefing.date ?? "") + " 아침 브리핑"
            return StatusLineState(main: text, suffix: nil, short: text, tone: .ink3, suffixTone: .ink3,
                                   symbol: nil, loading: loading, retry: false)
        case .yesterday:
            let text = "어제 아침 브리핑이에요"
            return StatusLineState(main: text, suffix: " · 오늘 것은 아직 없어요", short: text, tone: .ink3,
                                   suffixTone: .ink3, symbol: "clock", loading: loading, retry: false)
        case .older(let monthDay):
            let text = "\(monthDay) 브리핑이에요"
            return StatusLineState(main: text, suffix: " · 그 뒤로 올라온 게 없어요", short: text, tone: .ink3,
                                   suffixTone: .ink3, symbol: "clock", loading: loading, retry: false)
        case .unknown:
            let text = "아침 브리핑"
            return StatusLineState(main: text, suffix: nil, short: text, tone: .ink3, suffixTone: .ink3,
                                   symbol: nil, loading: loading, retry: false)
        }
    }
}

extension StatusLineState {
    /// X 소식 줄. 서버가 하루 한 번 모으는 소식이라 시간이 지나도 경고색을 쓰지 않는다(경고색은 받기 실패에만).
    /// - 받는 중: "X 소식을 받는 중이에요"(처음) / "새 X 소식을 받는 중이에요"
    /// - 받은 것 있음 + 실패: 연결 실패면 "인터넷에 연결되지 않았어요", 그 밖(풀지 못함 포함)은 "X 소식을 새로 받지 못했어요" + 다시 받기
    /// - 받은 것 있음: "오전 8:40에 모은 X 소식이에요"(하루 반이 넘으면 clock 기호)
    /// - 받은 것 없음 + 받기 끝: 빈 줄(목록 자리의 빈 화면이 한 문장과 행동을 맡음)
    static func x(_ snap: XSnapshot, loading: Bool, now: Date) -> StatusLineState {
        if loading {
            let text = snap.feed == nil ? "X 소식을 받는 중이에요" : "새 X 소식을 받는 중이에요"
            return StatusLineState(main: text, suffix: nil, short: text, tone: .ink3, suffixTone: .ink3,
                                   symbol: nil, loading: true, retry: false, opensSources: false)
        }
        guard let feed = snap.feed else {
            return StatusLineState(main: "", suffix: nil, short: "", tone: .ink3, suffixTone: .ink3,
                                   symbol: nil, loading: false, retry: false, opensSources: false)
        }
        if let failure = snap.failure {
            let offline = failure == .offline
            let text = offline ? "인터넷에 연결되지 않았어요" : "X 소식을 새로 받지 못했어요"
            return StatusLineState(main: text, suffix: nil, short: text, tone: .warning, suffixTone: .warning,
                                   symbol: offline ? "wifi.slash" : "exclamationmark.circle", loading: false,
                                   retry: true, opensSources: false)
        }
        guard let generated = TimeText.date(feed.generatedAt) else {
            let text = "X 리스트에서 모은 소식이에요"
            return StatusLineState(main: text, suffix: nil, short: text, tone: .ink3, suffixTone: .ink3,
                                   symbol: nil, loading: false, retry: false, opensSources: false)
        }
        let text = TimeText.clock(generated, now: now) + "에 모은 X 소식이에요"
        let old = now.timeIntervalSince(generated) > 36 * 3600
        return StatusLineState(main: text, suffix: nil, short: text, tone: .ink3, suffixTone: .ink3,
                               symbol: old ? "clock" : nil, loading: false, retry: false, opensSources: false)
    }
}

// MARK: - 구역 제목

/// 구역 제목(sectionTitle ink). symbol은 제목 앞 accent 기호(면·타일 없음, 브리핑 구역 머리에만 쓴다).
/// trailing은 오른쪽 끝 작은 글(fine ink3, 예: 참고할 것·관련 소식의 "N개").
/// 위·아래 간격은 화면(또는 SectionCard)이 정한다. 좌우 여백은 넣지 않는다.
/// 큰 글씨(AX)에서는 제목이 잘리지 않게 줄을 바꾸고, trailing은 제목 아래 줄로 내린다(QASection.titleRow와 같은 규칙).
/// 카드 머리는 구역을 서로 구별하는 유일한 글이라(늘었어요·비슷해요·줄었어요) 끝 낱말이 잘리면 안 된다.
struct SectionHeader: View {
    private let title: String
    private let symbol: String?
    private let trailing: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, symbol: String? = nil, trailing: String? = nil) {
        self.title = title
        self.symbol = symbol
        self.trailing = trailing
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        symbolView
                        titleText
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let trailing {
                        trailingText(trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    symbolView
                    titleText
                        .lineLimit(1)
                    Spacer(minLength: Space.s)
                    if let trailing {
                        trailingText(trailing)
                            .lineLimit(1)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var symbolView: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(Typo.rowMain)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
        }
    }

    private var titleText: some View {
        Text(title)
            .font(Typo.sectionTitle)
            .foregroundStyle(Palette.ink)
    }

    private func trailingText(_ text: String) -> some View {
        Text(text)
            .font(Typo.fine)
            .foregroundStyle(Palette.ink3)
    }
}

// MARK: - 허브 카드 (가독성 명세 2-3)

/// 허브 화면(브리핑·추세·주제 상세)의 묶음 하나: 회색 바탕 위 흰 카드(Palette.card, 모서리 16). 그림자·테두리 없음.
/// 머리(SectionHeader)는 안쪽 16, 위 16, 아래 4. 줄은 자기 위아래 안쪽(12)을 가지므로 머리 글과 첫 줄 글 사이 16,
/// 마지막 줄 아래 16이 된다. 제목 없는 카드는 위 4를 더해 첫 줄 글이 카드 위에서 16 떨어진다.
/// 안의 줄은 insideCard 환경으로 screenGutter가 16이 된다. 카드 바깥 좌우(cardMargin 16)를 스스로 넣는다.
/// 화면은 카드 사이에 Space.m(12)을 두고, 첫 카드는 상태 줄 아래 Space.m에서 시작한다.
/// 순차 등장(appearIn)은 카드 하나에 건다. 카드 안 줄에는 걸지 않는다(빈 카드가 먼저 보이지 않게).
struct SectionCard<Content: View>: View {
    private let title: String?
    private let symbol: String?
    private let trailing: String?
    private let content: Content

    init(_ title: String? = nil, symbol: String? = nil, trailing: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.trailing = trailing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                SectionHeader(title, symbol: symbol, trailing: trailing)
                    .padding(.horizontal, Space.l)
                    .padding(.top, Space.l)
                    .padding(.bottom, Space.xs)
            }
            content
        }
        .padding(.top, title == nil ? Space.xs : 0)
        .padding(.bottom, Space.xs)
        // 안의 글 길이와 상관없이 카드 폭은 늘 줄 폭 전체(카드마다 폭이 달라지지 않게)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
        // 누른 줄(surfacePressed)·비춤(accentSoft) 바탕이 모서리를 넘지 않게
        .clipShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
        .environment(\.insideCard, true)
        .cardMargin()
    }
}

// MARK: - 여러 문장 (가독성 명세 2-3)

/// 문장 여러 개. 기술 카드의 2문장 이상 문단·핵심 정리 펼침은 .paragraphs(점 없음, 단락 사이 12),
/// 원래 목록인 '어디에 쓰나요'만 .bullets(DotBullet, 줄 사이 8). 문장은 고치지 않고 그대로 보인다.
struct SentenceStack: View {
    enum Style {
        case paragraphs, bullets
    }

    private let sentences: [String]
    private let style: Style
    private let font: Font
    private let tone: Color
    private let selectable: Bool

    init(_ sentences: [String], style: Style = .paragraphs, font: Font = Typo.body, tone: Color = Palette.ink2,
         selectable: Bool = false) {
        self.sentences = sentences
        self.style = style
        self.font = font
        self.tone = tone
        self.selectable = selectable
    }

    var body: some View {
        switch style {
        case .paragraphs:
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(Array(sentences.enumerated()), id: \.offset) { _, sentence in
                    line(sentence)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .bullets:
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(Array(sentences.enumerated()), id: \.offset) { _, sentence in
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        DotBullet(font: font)
                        line(sentence)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func line(_ sentence: String) -> some View {
        let text = Text(sentence)
            .font(font)
            .lineSpacing(4)
            .foregroundStyle(tone)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        if selectable {
            text.textSelection(.enabled)
        } else {
            text
        }
    }
}

// MARK: - 늘고 준 정도 (가독성 명세 2-3)

/// 평소 대비 늘고 준 정도: 늘었음 arrow.up.right "+3"(accent) / 줄었음 arrow.down.right "−9"(ink2, U+2212) /
/// 기록 하루 "처음"(ink3). meta semibold 1줄.
/// 비슷함(flat)은 보이는 글이 없다("= 0"은 말할 것이 없는 기호라 지웠다). 세로로 쌓는 자리(추세 줄 오른쪽 칸: 건수 아래)에서는
/// 투명한 자리만 지켜 건수 위치·줄 높이가 다른 줄과 같다. 가로로 붙이는 자리(주제 상세 대표 숫자 줄, 큰 글씨 추세 줄)는
/// DeltaLabel.shows로 빼고 그린다(빈 간격이 남지 않게).
/// 추세 줄과 주제 상세가 쓴다. 장식이라 VoiceOver에서 숨긴다(줄 라벨이 문장으로 읽는다).
struct DeltaLabel: View {
    private let trend: TopicTrend

    init(_ trend: TopicTrend) {
        self.trend = trend
    }

    /// 보이는 글이 있는지(비슷함이면 false)
    static func shows(_ trend: TopicTrend) -> Bool {
        trend != .flat
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            if let symbol {
                Image(systemName: symbol)
            }
            Text(text)
        }
        .font(Typo.meta.weight(.semibold))
        .foregroundStyle(tone)
        .lineLimit(1)
        .fixedSize()
        .opacity(Self.shows(trend) ? 1 : 0)
        .accessibilityHidden(true)
    }

    private var symbol: String? {
        switch trend {
        case .up: return "arrow.up.right"
        case .down: return "arrow.down.right"
        case .flat: return nil
        case .noHistory: return nil
        }
    }

    private var text: String {
        switch trend {
        case .up(let n): return "+\(n)"
        case .down(let n): return "\u{2212}\(n)"
        case .flat: return "0"    // 보이지 않는 자리 글(높이만 잡음)
        case .noHistory: return "처음"
        }
    }

    private var tone: Color {
        switch trend {
        case .up: return Palette.accent
        case .down, .flat: return Palette.ink2
        case .noHistory: return Palette.ink3
        }
    }
}

// MARK: - 빈·오류·대기 (D-0-3)

enum EmptySymbol {
    case radar
    case system(String)
}

struct EmptyAction {
    let title: String
    let run: () -> Void
}

/// 남은 영역 가운데: 기호 / 12 / 제목 / 4 / 설명 / 16 / 버튼 하나.
/// maxHeight .infinity로 펼치므로 ScrollView 안에서는 화면이 높이를 정해 줘야 가운데에 온다.
/// 버튼 바탕은 흰 화면에서 surface, 회색 허브 화면(groupedScreen)에서 card(같은 회색이면 버튼이 글자처럼 보인다).
struct EmptyState: View {
    private let symbol: EmptySymbol
    private let title: String
    private let message: String?
    private let action: EmptyAction?
    @Environment(\.groupedScreen) private var groupedScreen
    @ScaledMetric(relativeTo: .title) private var ringSize: CGFloat = 64
    @ScaledMetric(relativeTo: .title) private var symbolSize: CGFloat = 28
    @ScaledMetric(relativeTo: .subheadline) private var buttonHeight: CGFloat = 44

    init(symbol: EmptySymbol = .radar, title: String, message: String? = nil, action: EmptyAction? = nil) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.action = action
    }

    var body: some View {
        VStack(spacing: 0) {
            symbolView
            Text(title)
                .font(Typo.rowMain)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.m)
            if let message {
                Text(message)
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.xs)
            }
            if let action {
                Button(action: action.run) {
                    Text(action.title)
                        .font(Typo.qaLabel)
                        .foregroundStyle(Palette.accent)
                        .lineLimit(1)
                        .padding(.horizontal, Space.gutter)
                        .frame(minHeight: buttonHeight)
                        .background(groupedScreen ? Palette.card : Palette.surface,
                                    in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .padding(.top, Space.l)
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var symbolView: some View {
        switch symbol {
        case .radar:
            RadarRings(size: ringSize, color: Palette.ink3)
        case .system(let name):
            Image(systemName: name)
                .resizable()
                .scaledToFit()
                .frame(width: symbolSize, height: symbolSize)
                .foregroundStyle(Palette.ink3)
                .accessibilityHidden(true)
        }
    }
}

extension EmptyState {
    /// 소식을 한 번도 받지 못했을 때 원인별 한 문장과 행동 하나(D-2 상태 표, D-7). 소식·추세 탭이 함께 써서
    /// 같은 원인에 같은 문장이 나온다. 서버 오류·없음은 D-6 출처 상태의 '받지 못했어요'와 같은 말.
    static func feedFailure(_ failure: LoadFailure?, retry: EmptyAction) -> EmptyState {
        switch failure {
        case .offline?:
            return EmptyState(title: "인터넷에 연결되지 않았어요", message: "연결되면 소식을 받아 올게요", action: retry)
        case .decode?:
            return EmptyState(title: "소식을 읽지 못했어요", message: "잠시 뒤 다시 받아 볼게요", action: retry)
        default:
            return EmptyState(title: "소식을 받지 못했어요", action: retry)
        }
    }
}

extension EmptyState {
    /// X 소식을 한 번도 받지 못했을 때(소식 탭 X 구간). 연결 실패는 소식(feedFailure)과 같은 말로, 풀지 못함(열쇠가 다름·
    /// 형식이 바뀜)은 읽기 실패(decode)와 같은 말로 보인다.
    static func xFailure(_ failure: LoadFailure?, retry: EmptyAction) -> EmptyState {
        switch failure {
        case .offline?:
            return EmptyState(title: "인터넷에 연결되지 않았어요", message: "연결되면 X 소식을 받아 올게요", action: retry)
        case .notFound?:
            return EmptyState(title: "아직 올라온 X 소식이 없어요", message: "올라오면 여기에 보여 드려요", action: retry)
        case .decode?:
            return EmptyState(title: "X 소식을 읽지 못했어요", message: "잠시 뒤 다시 받아 볼게요", action: retry)
        default:
            return EmptyState(title: "X 소식을 받지 못했어요", action: retry)
        }
    }
}

// MARK: - 스켈레톤 (첫 받기·찾는 중)

/// 회색 막대 하나(cardInset: 라이트는 surface와 같고, 다크는 카드 위에서도 보이게 한 단계 밝다). 맥박은 SkeletonRows가 통째로 준다.
struct SkeletonBlock: View {
    private let width: CGFloat?
    private let height: CGFloat
    private let radius: CGFloat

    init(width: CGFloat? = nil, height: CGFloat, radius: CGFloat = 4) {
        self.width = width
        self.height = height
        self.radius = radius
    }

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Palette.cardInset)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

enum SkeletonStyle {
    case feedRow, briefRow, topicRow, briefing, card
    case topicDetail            // 주제 상세: [카드: 대표 숫자 + 막대 그래프 160] → [카드: 머리 + FeedRow]
}

/// 실제 배치와 같은 모양의 회색 자리. 줄 높이는 같은 글자 스타일·같은 줄 수로 잡아 받은 뒤 화면이 튀지 않는다.
/// 모양은 그 줄을 그리는 파일이 가진다(가독성 명세 2-3 표). 여기서는 나눠 부르고 맥박만 준다.
///   .feedRow → FeedRowSkeleton(FeedRows.swift), .briefRow·.briefing → BriefRowSkeleton·BriefingSkeleton(BriefingRows.swift),
///   .topicRow·.topicDetail → TopicSkeleton·TopicDetailSkeleton(TopicRows.swift), .card → 이 파일(기술 카드).
/// 모든 모양이 좌우 여백(screenGutter·SectionCard)을 스스로 넣는다.
struct SkeletonRows: View {
    private let style: SkeletonStyle
    private let count: Int
    @ScaledMetric(relativeTo: .title3) private var statMinHeight: CGFloat = 64

    init(_ style: SkeletonStyle, count: Int = 6) {
        self.style = style
        self.count = count
    }

    var body: some View {
        content
            .modifier(SkeletonPulse())
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch style {
        case .feedRow:
            VStack(spacing: 0) {
                ForEach(0..<max(count, 0), id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    FeedRowSkeleton()
                }
            }
        case .briefRow:
            VStack(spacing: 0) {
                ForEach(0..<max(count, 0), id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    BriefRowSkeleton()
                }
            }
        case .topicRow:
            TopicSkeleton(count: count)
        case .briefing:
            BriefingSkeleton()
        case .card:
            card
        case .topicDetail:
            TopicDetailSkeleton(count: count)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonText(font: Typo.eyebrowStrong, lines: 1, widths: [.fraction(0.35)])
                .padding(.top, Space.s)
            SkeletonText(font: Typo.cardTitle, lines: 1, widths: [.fraction(0.6)])
                .padding(.top, Space.s)
            SkeletonText(font: Typo.deck, lines: 2, widths: [.fraction(1), .fraction(0.75)])
                .padding(.top, Space.m)
            statCells
                .padding(.top, 20)
        }
        .screenGutter()
    }

    /// StatGrid 칸 3개(값 stat 1줄 + 설명 fine 1줄, 안쪽 12, 최소 높이 64)와 같은 높이의 빈 칸
    private var statCells: some View {
        HStack(alignment: .top, spacing: Space.s) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 2) {
                    Text(" ")
                        .font(Typo.stat)
                        .lineLimit(1)
                    Text(" ")
                        .font(Typo.fine)
                        .lineLimit(1)
                }
                .hidden()
                .padding(Space.m)
                .frame(maxWidth: .infinity, minHeight: statMinHeight, alignment: .topLeading)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
            }
        }
    }
}

/// 카드 모양 스켈레톤의 머리 자리. SectionCard(nil) { … } 첫 줄로 두면 SectionCard(제목)의 머리와 높이·위치가 같다
/// (제목 없는 카드가 더하는 위 4 + 여기 위 12 = 머리 위 16, 아래 4). symbol이면 제목 앞 기호 자리도 둔다.
/// trailing이면(받은 머리에 "N개"가 있으면) 큰 글씨(AX)에서 SectionHeader처럼 제목 아래 2에 fine 1줄 자리를 둔다.
struct SkeletonCardHeader: View {
    private let width: CGFloat
    private let symbol: Bool
    private let trailing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var symbolWidth: CGFloat = 20

    init(width: CGFloat = 100, symbol: Bool = false, trailing: Bool = false) {
        self.width = width
        self.symbol = symbol
        self.trailing = trailing
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: Space.s) {
                if symbol {
                    SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(1)])
                        .frame(width: symbolWidth)
                }
                SkeletonText(font: Typo.sectionTitle, lines: 1, widths: [.fixed(width)])
            }
            if trailing && typeSize.isAccessibilitySize {
                SkeletonText(font: Typo.fine, lines: 1, widths: [.fixed(40)])
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.l - Space.xs)
        .padding(.bottom, Space.xs)
    }
}

/// 스켈레톤 막대 너비: 줄 폭에 대한 비율 또는 고정 pt
enum SkeletonWidth {
    case fraction(CGFloat)
    case fixed(CGFloat)
}

/// 같은 글자 스타일·같은 줄 수의 투명 글자로 높이를 잡고, 그 위에 줄마다 막대를 그린다.
/// trailing이면 막대를 오른쪽에 붙인다(오른쪽 숫자 칸).
struct SkeletonText: View {
    let font: Font
    let lines: Int
    let widths: [SkeletonWidth]
    var lineSpacing: CGFloat = 0
    var trailing: Bool = false

    var body: some View {
        Text(" ")
            .font(font)
            .lineSpacing(lineSpacing)
            .lineLimit(max(lines, 1), reservesSpace: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hidden()
            .overlay(alignment: trailing ? .topTrailing : .topLeading) {
                GeometryReader { geo in
                    VStack(alignment: trailing ? .trailing : .leading, spacing: 0) {
                        ForEach(0..<max(lines, 1), id: \.self) { i in
                            SkeletonBlock(width: barWidth(i, total: geo.size.width),
                                          height: lineHeight(geo.size.height) * 0.6)
                                .frame(height: lineHeight(geo.size.height))
                        }
                    }
                    .frame(width: geo.size.width, alignment: trailing ? .trailing : .leading)
                }
            }
    }

    private func lineHeight(_ total: CGFloat) -> CGFloat {
        total / CGFloat(max(lines, 1))
    }

    private func barWidth(_ index: Int, total: CGFloat) -> CGFloat {
        guard !widths.isEmpty else { return total }
        switch widths[min(index, widths.count - 1)] {
        case .fraction(let f): return max(total * f, 0)
        case .fixed(let w): return min(w, total)
        }
    }
}

/// 맥박: 투명도 0.55 ↔ 1.0, 0.9초 반복. 움직임 줄이기면 0.7 고정(repeatForever는 움직임 줄이기가 꺼졌을 때만 건다).
struct SkeletonPulse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    init() {}

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion ? 0.7 : (dim ? 0.55 : 1.0))
            .onAppear {
                if reduceMotion { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    dim = true
                }
            }
    }
}

// MARK: - 칩 (D-2 ③)

/// 가로 스크롤 칩 줄. 고름 = accentSoft + accent semibold, 아님 = surface + ink2. 실패한 출처는 앞에 경고 기호.
/// 좌우 여백(screenGutter)을 스스로 넣는다.
struct ChipBar<Option: Hashable & Identifiable>: View {
    private let options: [Option]
    @Binding private var selection: Option
    private let title: (Option) -> String
    private let failed: (Option) -> Bool
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 32

    init(options: [Option], selection: Binding<Option>, title: @escaping (Option) -> String,
         failed: @escaping (Option) -> Bool = { _ in false }) {
        self.options = options
        self._selection = selection
        self.title = title
        self.failed = failed
    }

    /// 칩은 보이는 높이(32)를 지키고 누르는 영역만 44로 넓힌다(C-3). 가로 스크롤이 넘친 영역을 자르지 않게
    /// 스크롤 자체를 위아래로 키우고, 바깥 배치는 음수 여백으로 그대로 둔다.
    private var hitPad: CGFloat {
        max(0, (44 - height) / 2)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    ForEach(options) { option in
                        chip(option)
                            .id(option.id)
                    }
                }
                .screenGutter()
                .padding(.vertical, hitPad)
            }
            .onChange(of: selection) { _, newValue in
                withAnimation(reduceMotion ? nil : Motion.select) {
                    proxy.scrollTo(newValue.id, anchor: .center)
                }
            }
        }
        .frame(height: height + hitPad * 2)
        .padding(.vertical, -hitPad)
    }

    private func chip(_ option: Option) -> some View {
        let selected = option == selection
        return Button {
            withAnimation(reduceMotion ? nil : Motion.select) {
                selection = option
            }
        } label: {
            HStack(spacing: Space.xs) {
                if failed(option) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Palette.warning)
                }
                // 고르면 굵어져도 칩 폭이 그대로이게, 굵은 글로 폭을 잡고 그 위에 보이는 글을 둔다(뒤 칩이 밀리지 않음).
                ZStack {
                    Text(title(option))
                        .font(Typo.rowSub.weight(.semibold))
                        .hidden()
                        .accessibilityHidden(true)
                    Text(title(option))
                        .font(selected ? Typo.rowSub.weight(.semibold) : Typo.rowSub.weight(.medium))
                        .foregroundStyle(selected ? Palette.accent : Palette.ink2)
                }
                .lineLimit(1)
            }
            .font(Typo.rowSub.weight(.medium))
            .padding(.horizontal, 14)
            .frame(height: height)
            .background {
                ZStack {
                    Capsule().fill(Palette.surface)
                    if selected {
                        Capsule()
                            .fill(Palette.accentSoft)
                            .matchedGeometryEffect(id: "chip.selected", in: namespace)
                    }
                }
            }
            .hitArea(vertical: hitPad)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - 작은 조각

/// 목록 기호: 지름 4pt 원(ink3). 글자 " · "로 목록을 만들지 않는다(D-0-1 12).
/// 투명 글자로 줄 높이와 첫 줄 기준선을 가지므로 HStack(alignment: .firstTextBaseline)에 그대로 둔다.
struct DotBullet: View {
    private let font: Font

    init(font: Font = Typo.body) {
        self.font = font
    }

    var body: some View {
        Text(" ")
            .font(font)
            .frame(width: Space.s)
            .hidden()
            .overlay {
                Circle()
                    .fill(Palette.ink3)
                    .frame(width: 4, height: 4)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - 누름

/// 버튼·상자: 누르면 0.97 + easeOut(0.12), 놓으면 spring. 움직임 줄이기면 크기 변화 없이 불투명도만.
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(configuration.isPressed ? Animation.easeOut(duration: 0.12) : Motion.press(reduce: reduceMotion),
                       value: configuration.isPressed)
    }
}

/// 목록 줄: 누르는 동안 바탕 surfacePressed(모서리 12, 좌우 8 들임 — 고른 줄 표시와 같은 모양).
struct RowPressStyle: ButtonStyle {
    init() {}

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                        .fill(Palette.surfacePressed)
                        .padding(.horizontal, Space.s)
                }
            }
            .contentShape(Rectangle())
    }
}

// MARK: - 처음 등장·비춤

/// 실행 뒤 처음 데이터가 그려질 때만 줄마다 0.03초씩(8줄까지) 떠오른다. model.didFirstAppear 뒤로는 바로 보인다.
/// 움직임 줄이기면 한꺼번에 0.2초 투명도만.
struct AppearIn: ViewModifier {
    let index: Int
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    init(index: Int) {
        self.index = index
    }

    private var visible: Bool {
        shown || model.didFirstAppear
    }

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 8)
            .onAppear {
                guard !shown, !model.didFirstAppear else { return }
                model.noteFirstAppear()
                withAnimation(Motion.appear(index: index, reduce: reduceMotion)) {
                    shown = true
                }
            }
    }
}

/// 딥링크·교차 연결로 도착한 줄: 바탕 accentSoft → 투명(1.2초). 움직임 줄이기면 0.6초 투명도.
/// 모양은 고른 줄과 같다(모서리 12, 좌우 8 들임).
struct HighlightBackground: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    init(active: Bool) {
        self.active = active
    }

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(Palette.accentSoft)
                    .padding(.horizontal, Space.s)
                    .opacity(lit ? 1 : 0)
            }
            .task(id: active) {
                guard active else { return }
                lit = true
                // 켜진 바탕이 한 번 그려진 뒤에 사라지기 시작하게 한 박자 둔다.
                try? await Task.sleep(nanoseconds: 50_000_000)
                withAnimation(.easeOut(duration: reduceMotion ? 0.6 : Motion.highlightSeconds)) {
                    lit = false
                }
            }
    }
}

extension View {
    func appearIn(_ index: Int) -> some View {
        modifier(AppearIn(index: index))
    }

    func highlighted(_ active: Bool) -> some View {
        modifier(HighlightBackground(active: active))
    }

    /// 보이는 배치(크기·위치)는 그대로 두고 누르는 영역만 insets만큼 넓힌다(C-3 누르는 영역 최소 44×44).
    /// 버튼 라벨 안에서 쓴다. 넓힌 부분이 옆 요소와 겹치지 않게 화면 쪽에서 값을 고른다.
    func hitArea(_ insets: EdgeInsets) -> some View {
        self
            .padding(insets)
            .contentShape(Rectangle())
            .padding(EdgeInsets(top: -insets.top, leading: -insets.leading,
                                bottom: -insets.bottom, trailing: -insets.trailing))
    }

    /// 위아래(·양옆)를 같은 값으로 넓힌다.
    func hitArea(vertical: CGFloat, horizontal: CGFloat = 0) -> some View {
        hitArea(EdgeInsets(top: vertical, leading: horizontal, bottom: vertical, trailing: horizontal))
    }
}
