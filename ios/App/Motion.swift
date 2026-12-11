import SwiftUI

// 모션 부품(개편 v3 명세 3장). 화면 파일은 여기 부품만 쓰고 애니메이션 값을 따로 짓지 않는다(값은 Tokens의 Motion).
// 모두 움직임 줄이기(Reduce Motion)면 자리 이동·크기 변화 없이 짧은 페이드(Motion.fade)로 바뀐다.
// 부품: LoopGate(배경 루프를 돌려도 되는지) · StaggerIn(I1) · PressScale(I2) · RollingNumber · Haptic(I13)

// MARK: - 보이는 탭

/// 이 화면이 지금 보이는 탭에 있는지(RootView가 탭마다 넣는다). 탭 4개를 모두 살려 두고 보이기만 바꾸므로
/// 가려진 탭의 배경 루프는 이 값으로 멈춘다.
struct TabIsActiveKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var tabIsActive: Bool {
        get { self[TabIsActiveKey.self] }
        set { self[TabIsActiveKey.self] = newValue }
    }
}

// MARK: - 루프 게이트

/// 배경 루프(레이더 부채꼴·핑·블립 맥박)를 돌려도 되는지 정해 content에 넘긴다.
/// 화면에 나타나 있고(onAppear~onDisappear), 보이는 탭이고, 앱이 앞에 있고(scenePhase .active), 움직임 줄이기가 꺼져 있을 때만 true.
///
///     LoopGate { running in
///         TimelineView(.animation(paused: !running)) { ... }
///     }
struct LoopGate<Content: View>: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.tabIsActive) private var tabIsActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var onScreen = false
    private let content: (Bool) -> Content

    init(@ViewBuilder content: @escaping (Bool) -> Content) {
        self.content = content
    }

    var body: some View {
        content(onScreen && tabIsActive && scenePhase == .active && !reduceMotion)
            .onAppear { onScreen = true }
            .onDisappear { onScreen = false }
    }
}

// MARK: - I1 차례로 떠오름

/// 처음 그려질 때 위에서부터 차례로 떠오른다(0.035초 간격, 8줄까지). 9번째 줄부터는 기다리지 않고 바로 보인다
/// (긴 목록을 내리며 새로 그려지는 줄이 늦게 떠오르지 않게). 움직임 줄이기면 자리 이동 없이 짧은 페이드.
/// 실행마다 한 번만 떠오르게 하려면 기존 appearIn(_:)을 쓴다(AppModel.didFirstAppear 기준).
struct StaggerIn: ViewModifier {
    private let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Bool

    init(index: Int) {
        self.index = index
        _shown = State(initialValue: index >= Motion.staggerLimit)
    }

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .onAppear {
                guard !shown else { return }
                withAnimation(Motion.stagger(index: index, reduce: reduceMotion)) {
                    shown = true
                }
            }
    }
}

extension View {
    /// I1. 목록 줄·카드에 순번을 넘겨 건다.
    func staggerIn(_ index: Int) -> some View {
        modifier(StaggerIn(index: index))
    }
}

// MARK: - I2 누름

/// 누르는 줄·카드(I2): 누르면 0.97로 살짝 눌리고 바탕이 진해지며(다크에서는 밝아짐), 손을 떼면 스프링으로 돌아온다.
/// pressedTint가 nil이면 바탕은 그대로(도구 버튼·탭바처럼 스스로 바탕을 가진 것). 움직임 줄이기면 크기 변화 없이 바탕·불투명도만.
///
///     Button { … } label: { Row() }.buttonStyle(.pressScale)
///     Button { … } label: { Card() }.buttonStyle(PressScale(cornerRadius: Radius.card))
struct PressScale: ButtonStyle {
    private let scale: CGFloat
    private let cornerRadius: CGFloat
    private let pressedTint: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(scale: CGFloat = 0.97, cornerRadius: CGFloat = Radius.tile, pressedTint: Bool = true) {
        self.scale = scale
        self.cornerRadius = cornerRadius
        self.pressedTint = pressedTint
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .overlay {
                if pressedTint {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Palette.ink.opacity(pressed ? 0.06 : 0))
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(pressed && !reduceMotion ? scale : 1)
            .opacity(pressed && reduceMotion ? 0.85 : 1)
            .animation(pressed ? Animation.easeOut(duration: 0.12) : Motion.press(reduce: reduceMotion), value: pressed)
    }
}

extension ButtonStyle where Self == PressScale {
    /// 기본 누름(0.97, 모서리 14, 바탕 진해짐)
    static var pressScale: PressScale { PressScale() }
}

// MARK: - 굴러가는 숫자

/// 지표 숫자(명세 2장 모티프 4). 값이 바뀔 때 자리마다 굴러간다(contentTransition .numericText).
/// 글만 바뀌므로 중간에 엉뚱한 값을 보이지 않는다. 숫자는 rounded + monospacedDigit(Typo.stat 등)로 폭이 흔들리지 않는다.
/// 움직임 줄이기면 짧은 페이드로 바뀐다.
///
///     RollingNumber(1234)                                  // "1,234"
///     RollingNumber(value: 12.5, text: "+12.5%", font: Typo.numeral, color: Palette.signal)
struct RollingNumber: View {
    private let value: Double
    private let text: String
    private let font: Font
    private let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ value: Int, font: Font = Typo.stat, color: Color = Palette.ink) {
        self.value = Double(value)
        self.text = value.formatted(.number)
        self.font = font
        self.color = color
    }

    init(value: Double, text: String, font: Font = Typo.stat, color: Color = Palette.ink) {
        self.value = value
        self.text = text
        self.font = font
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(reduceMotion ? .opacity : .numericText(value: value))
            .animation(reduceMotion ? Motion.fade : Motion.select, value: value)
    }
}

// MARK: - I13 햅틱

/// 햅틱 종류(I13): 탭 전환 selection, 저장 success, 새로고침 완료 light, 오류 warning. 시스템 sensoryFeedback만 쓴다.
enum Haptic {
    case selection, success, light, warning

    var feedback: SensoryFeedback {
        switch self {
        case .selection: return .selection
        case .success: return .success
        case .light: return .impact(weight: .light)
        case .warning: return .warning
        }
    }
}

extension View {
    /// trigger가 바뀔 때마다 햅틱 한 번.
    ///
    ///     .haptic(.success, trigger: savedCount)
    func haptic<T: Equatable>(_ kind: Haptic, trigger: T) -> some View {
        sensoryFeedback(kind.feedback, trigger: trigger)
    }
}
