import SwiftUI

// 작업자 A(브리핑·추세) 전용 부품(개편 v3 명세 2·3·4장). 토대 부품(Motion·Graphics·ScrollHeader)만 조합하고
// 애니메이션 값·색은 Tokens(Motion·Palette)에서만 가져온다.
// - ACard: 허브 화면 카드(모서리 Radius.card 20, 안 여백 20). 토대의 SectionCard(모서리 16·안 16)는 그대로 두고 따로 둔다.
// - rowGutter(): 카드 안이면 카드 안 여백(20), 밖이면 화면 여백(screenGutter)
// - SourceTile: 출처 타일(SourceStyle 색의 옅은 면 + 출처 기호)
// - RadarEmpty: 빈·오류 화면(I14) = 레이더 원 + 한 문장 + 버튼 하나
// - TrendDelta: 늘고 준 정도(굴러가는 숫자)
// - scrollVisible: iOS 18에서 스크롤로 화면 밖에 나가면 false(배경 루프 멈춤용, 17은 늘 true)

// MARK: - 줄 들임

enum ACardMetrics {
    /// 카드 안 여백(명세 4장 '카드 안 여백 20')
    static let inset: CGFloat = 20
    /// 카드 사이(명세 4장 '카드 사이 16')
    static let gap: CGFloat = 16
}

private struct RowInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    /// 카드 안 줄의 좌우 들임(ACard·브리핑 머리 카드가 넣는다). nil이면 화면 여백.
    var rowInset: CGFloat? {
        get { self[RowInsetKey.self] }
        set { self[RowInsetKey.self] = newValue }
    }
}

private struct RowGutter: ViewModifier {
    @Environment(\.rowInset) private var inset

    @ViewBuilder
    func body(content: Content) -> some View {
        if let inset {
            content.padding(.horizontal, inset)
        } else {
            content.screenGutter()
        }
    }
}

extension View {
    /// 줄 좌우 여백: ACard 안이면 20, 밖(흰 목록)이면 화면 여백(아이폰 20·아이패드 24).
    func rowGutter() -> some View {
        modifier(RowGutter())
    }
}

// MARK: - 카드

/// 허브 화면 카드(명세 4장): card 바탕, 모서리 20, 안 여백 20, 그림자 없음. 카드 바깥 좌우는 cardMargin(16)을 스스로 넣는다.
/// 머리(SectionHeader)는 위 20·좌우 20, 줄은 rowGutter(또는 screenGutter)로 좌우 20을 스스로 넣고 위아래 12를 가진다(첫 줄 글은 머리 아래 16).
/// 처음 등장(staggerIn)은 카드 하나에 건다(빈 카드가 먼저 보이지 않게).
struct ACard<Content: View>: View {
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
                    .padding(.horizontal, ACardMetrics.inset)
                    .padding(.top, ACardMetrics.inset)
                    .padding(.bottom, Space.xs)
            }
            content
        }
        .padding(.top, title == nil ? Space.s : 0)
        .padding(.bottom, Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        // 누른 줄 바탕·비춤이 모서리를 넘지 않게
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        // 토대 줄(FeedRow·PillSegment 칩 등)의 screenGutter도 카드 안 여백 20이 되게: insideCard(16)를 끄고
        // 크기 등급을 compact로 넘긴다(screenGutter = Space.gutter 20). 카드 안에서 크기 등급을 읽는 것은 screenGutter뿐이다.
        .environment(\.insideCard, false)
        .environment(\.horizontalSizeClass, .compact)
        .environment(\.rowInset, ACardMetrics.inset)
        .cardMargin()
    }
}

// MARK: - 출처 타일 (모티프 5)

/// 출처마다 작은 둥근 네모 + 출처 기호(SourceStyle 색, 옅은 면 라이트 12%·다크 18%). 글자 크기를 따라 커지되 1.5배까지.
/// 모서리는 Radius.tile(14)과 한 변의 35% 중 작은 값. 장식이 아니라 출처를 말하므로 VoiceOver는 출처 이름을 읽는다.
struct SourceTile: View {
    private let source: String
    private let size: CGFloat
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @Environment(\.colorScheme) private var colorScheme

    init(source: String, size: CGFloat = 40) {
        self.source = source
        self.size = size
    }

    var body: some View {
        let side = size * min(scale, 1.5)
        let tint = SourceStyle.color(source, colorScheme)
        Image(systemName: SourceStyle.symbol(source))
            .font(.system(size: side * 0.4, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: side, height: side)
            .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: RoundedRectangle(cornerRadius: min(Radius.tile, side * 0.35), style: .continuous))
            .accessibilityLabel(SourceStyle.label(source))
    }
}

// MARK: - 빈·오류 (I14)

/// 남은 영역 가운데: 레이더 원(RadarScope) / 20 / 한 문장(rowMain) / 20 / 버튼 하나(accent 알약).
/// spins: 기다리는 중인 빈 화면(아직 올라온 것이 없음)이면 부채꼴이 천천히 돈다. 오류·연결 없음은 멈춘 그림.
/// maxHeight .infinity로 펼치므로 ScrollView 안에서는 화면이 높이를 정해 줘야 가운데에 온다.
struct RadarEmpty: View {
    private let title: String
    private let action: EmptyAction?
    private let spins: Bool
    @ScaledMetric(relativeTo: .title) private var scopeSize: CGFloat = 120
    @ScaledMetric(relativeTo: .subheadline) private var buttonHeight: CGFloat = 48

    init(_ title: String, action: EmptyAction? = nil, spins: Bool = false) {
        self.title = title
        self.action = action
        self.spins = spins
    }

    var body: some View {
        VStack(spacing: 0) {
            RadarScope(size: min(scopeSize, 180), ringOpacity: 0.45, sweepOpacity: 0.35, spins: spins)
            Text(title)
                .font(Typo.rowMain)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, ACardMetrics.inset)
            if let action {
                Button(action: action.run) {
                    Text(action.title)
                        .font(Typo.qaLabel)
                        .foregroundStyle(Palette.onAccent)
                        .lineLimit(1)
                        .padding(.horizontal, Space.xl)
                        .frame(minHeight: buttonHeight)
                        .background(Palette.accent, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScale(scale: 0.96, pressedTint: false))
                .padding(.top, ACardMetrics.inset)
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

extension RadarEmpty {
    /// 소식을 한 번도 받지 못했을 때 원인별 한 문장(EmptyState.feedFailure와 같은 원인 → 같은 말, 한 문장으로).
    static func feedFailure(_ failure: LoadFailure?, retry: EmptyAction) -> RadarEmpty {
        switch failure {
        case .offline?:
            return RadarEmpty("인터넷에 연결되면 소식을 받아 올게요", action: retry)
        case .decode?:
            return RadarEmpty("소식을 읽지 못했어요", action: retry)
        default:
            return RadarEmpty("소식을 받지 못했어요", action: retry)
        }
    }
}

// MARK: - 늘고 준 정도 (굴러가는 숫자)

/// 늘었음 arrow.up.right "+3"(signal: 급상승 색) / 줄었음 arrow.down.right "−9"(ink2, U+2212) / 기록 하루 "처음"(ink3).
/// 비슷함은 보이는 글 없이 자리만 지킨다(세로로 쌓는 자리에서 줄 높이가 같게). 가로로 붙이는 자리는 shows로 빼고 그린다.
/// 숫자는 RollingNumber라 새로고침·주제 바꾸기에 굴러간다. 장식이라 VoiceOver에서 숨긴다(줄 라벨이 문장으로 읽는다).
struct TrendDelta: View {
    private let trend: TopicTrend
    private let font: Font

    init(_ trend: TopicTrend, font: Font = Typo.meta.weight(.semibold)) {
        self.trend = trend
        self.font = font
    }

    static func shows(_ trend: TopicTrend) -> Bool {
        trend != .flat
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            if let symbol {
                Image(systemName: symbol)
                    .font(font)
                    .foregroundStyle(tone)
            }
            RollingNumber(value: value, text: text, font: font, color: tone)
        }
        .lineLimit(1)
        .fixedSize()
        .opacity(Self.shows(trend) ? 1 : 0)
        .accessibilityHidden(true)
    }

    private var symbol: String? {
        switch trend {
        case .up: return "arrow.up.right"
        case .down: return "arrow.down.right"
        case .flat, .noHistory: return nil
        }
    }

    private var value: Double {
        switch trend {
        case .up(let n): return Double(n)
        case .down(let n): return -Double(n)
        case .flat, .noHistory: return 0
        }
    }

    private var text: String {
        switch trend {
        case .up(let n): return "+\(n)"
        case .down(let n): return "\u{2212}\(n)"
        case .flat: return "0"
        case .noHistory: return "처음"
        }
    }

    private var tone: Color {
        switch trend {
        case .up: return Palette.signal
        case .down, .flat: return Palette.ink2
        case .noHistory: return Palette.ink3
        }
    }
}

// MARK: - 스크롤로 보이는지

private struct ScrollVisible: ViewModifier {
    @Binding var visible: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollVisibilityChange(threshold: 0.05) { shown in
                    visible = shown
                }
        } else {
            content
        }
    }
}

extension View {
    /// iOS 18: 스크롤로 화면 밖에 나가면 visible = false(배경 루프를 멈추려고). 17은 바꾸지 않는다(LoopGate가 탭·앱 상태로 멈춤).
    func scrollVisible(_ visible: Binding<Bool>) -> some View {
        modifier(ScrollVisible(visible: visible))
    }
}

// MARK: - 남색 위 비춤

/// 남색 머리 카드 안 줄의 비춤(딥링크로 도착): 흰 8% 면 → 투명. accentSoft 비춤은 남색 위에서 흰 글이 안 읽혀 따로 둔다.
/// 시간은 토대 비춤과 같다(Motion.highlightSeconds, 움직임 줄이기면 0.6초 투명도).
struct NavyHighlight: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    init(active: Bool) {
        self.active = active
    }

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .padding(.horizontal, Space.s)
                    .opacity(lit ? 1 : 0)
            }
            .task(id: active) {
                guard active else { return }
                lit = true
                try? await Task.sleep(nanoseconds: 50_000_000)
                withAnimation(.easeOut(duration: reduceMotion ? 0.6 : Motion.highlightSeconds)) {
                    lit = false
                }
            }
    }
}

extension View {
    func navyHighlighted(_ active: Bool) -> some View {
        modifier(NavyHighlight(active: active))
    }
}

// MARK: - 글자

enum ATypo {
    /// 요약 카드의 큰 숫자(34 rounded 굵게). 숫자 3단(figure 28)보다 한 단계 큰 '화면 주인공' 숫자 하나에만 쓴다.
    static let hero: Font = .system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()
}
