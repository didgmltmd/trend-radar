import SwiftUI
import UIKit

// 밀어 넣은 화면(기술 카드·X 글·주제 상세)의 직접 만든 접히는 머리(개편 v3 명세 I10). 시스템 내비게이션 막대 대신 쓴다.
//
// 짜임: [머리 막대: 안전 영역 아래 끝에 고정, 불투명]
//         왼쪽 원형 뒤로 버튼(36, VoiceOver "뒤로") · 위 줄(작은 글씨: "지금 뜨는 · 1/12") ↔ 접히면 작은 이름(17) · 오른쪽 도구
//       [스크롤 내용 안의 큰 이름 = .pushedHeaderTitle()]  스크롤해 큰 이름이 막대 뒤로 들어가면 막대가 접힌 머리(작은 이름 + 구분선)가 된다.
//
// 내비게이션 막대를 숨겨도 가장자리를 밀어 뒤로 가기가 되도록 SwipeBackEnabler가 그 스택의 interactivePopGestureRecognizer를 살린다.
//
// 쓰는 법
//     ScrollView { … Text(name).pushedHeaderTitle() … }
//         .pushedHeader(title: name, eyebrow: "지금 뜨는 · 1/12") { 도구 }
//
// 주제 상세(TrendsView.TopicDetailView)에 붙일 때(합칠 때 그 파일에서):
//     ScrollView 맨 위에 PushedLargeTitle(topic.name)을 두고, 화면 뿌리의 .navigationTitle/.navigationBarTitleDisplayMode 대신
//     .pushedHeader(title: topic?.name ?? "", background: Palette.grouped)

// MARK: - 접힘 상태

/// 밀어 넣은 화면 머리 하나의 접힘 정도(0 펼침 … 1 접힘). 1/20 단위로 끊어 바뀔 때만 알린다(막대만 다시 그림).
final class PushedHeaderModel: ObservableObject {
    @Published private(set) var progress: CGFloat = 0
    /// 머리 막대 아래 끝(전역 y)
    var barBottom: CGFloat = .nan

    func titleMoved(_ frame: CGRect) {
        guard barBottom.isFinite else { return }
        let raw = (barBottom - frame.minY) / max(frame.height, 1)
        let clamped = min(max(raw, 0), 1)
        let stepped = (clamped * 20).rounded() / 20
        if stepped != progress { progress = stepped }
    }
}

struct PushedHeaderModelKey: EnvironmentKey {
    static var defaultValue: PushedHeaderModel? { nil }
}

extension EnvironmentValues {
    /// 지금 밀어 넣은 화면 머리의 접힘 상태(pushedHeader가 넣는다)
    var pushedHeaderModel: PushedHeaderModel? {
        get { self[PushedHeaderModelKey.self] }
        set { self[PushedHeaderModelKey.self] = newValue }
    }
}

// MARK: - 붙이는 법

extension View {
    /// 밀어 넣은 화면 머리. 내비게이션 막대를 숨기고, 뒤로 원형 버튼·작은 이름·도구를 가진 불투명 막대를 위 안전 영역 아래에 붙인다.
    /// - title: 접혔을 때 막대에 보일 이름(큰 이름이 막대 뒤로 들어가면 나타남)
    /// - eyebrow: 펼쳤을 때 위 줄 작은 글씨(없으면 비움)
    /// - pinnedTitle: true면 처음부터 막대에 이름을 둔다(큰 이름이 없는 화면: X 글). 구분선만 스크롤에 따라 나타난다.
    /// - background: 막대 바탕(화면 바탕과 같게). 회색 허브 화면이면 Palette.grouped.
    func pushedHeader<Tools: View>(title: String, eyebrow: String? = nil, pinnedTitle: Bool = false,
                                   background: Color = Palette.canvas,
                                   @ViewBuilder tools: () -> Tools) -> some View {
        modifier(PushedHeader(title: title, eyebrow: eyebrow, pinnedTitle: pinnedTitle,
                              background: background, tools: tools()))
    }

    func pushedHeader(title: String, eyebrow: String? = nil, pinnedTitle: Bool = false,
                      background: Color = Palette.canvas) -> some View {
        modifier(PushedHeader(title: title, eyebrow: eyebrow, pinnedTitle: pinnedTitle,
                              background: background, tools: EmptyView()))
    }

    /// 스크롤 내용 안의 큰 이름(또는 맨 위 첫 줄)에 붙인다. 이것이 막대 뒤로 들어가는 정도가 머리 접힘이다.
    func pushedHeaderTitle() -> some View {
        modifier(PushedHeaderTitleTracker())
    }
}

/// 주제 상세처럼 내용에 큰 이름이 따로 없는 화면이 스크롤 맨 위에 두는 큰 이름(28 굵게).
struct PushedLargeTitle: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Typo.headerTitle)
            .foregroundStyle(Palette.ink)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .screenGutter()
            .padding(.bottom, Space.s)
            .accessibilityAddTraits(.isHeader)
            .pushedHeaderTitle()
    }
}

private struct PushedHeaderTitleTracker: ViewModifier {
    @Environment(\.pushedHeaderModel) private var header

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geo in
                    let frame = geo.frame(in: .global)
                    Color.clear
                        .onAppear { header?.titleMoved(frame) }
                        .onChange(of: frame) { _, newValue in
                            header?.titleMoved(newValue)
                        }
                }
            }
    }
}

private struct PushedHeader<Tools: View>: ViewModifier {
    let title: String
    let eyebrow: String?
    let pinnedTitle: Bool
    let background: Color
    let tools: Tools

    /// 참조만 쥔다(지켜보지 않음): 접힘이 바뀌어도 화면 전체가 아니라 막대만 다시 그려진다.
    @State private var header = PushedHeaderModel()

    func body(content: Content) -> some View {
        content
            .environment(\.pushedHeaderModel, header)
            .safeAreaInset(edge: .top, spacing: 0) {
                PushedHeaderBar(header: header, title: title, eyebrow: eyebrow, pinnedTitle: pinnedTitle,
                                background: background, tools: tools)
                    .background {
                        GeometryReader { geo in
                            let bottom = geo.frame(in: .global).maxY
                            Color.clear
                                .onAppear { header.barBottom = bottom }
                                .onChange(of: bottom) { _, newValue in header.barBottom = newValue }
                        }
                    }
            }
            .navigationTitle(title)
            .toolbar(.hidden, for: .navigationBar)
            .background {
                SwipeBackEnabler()
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
    }
}

/// 머리 막대. 높이는 접힘과 상관없이 같다(위 줄과 작은 이름을 겹쳐 두고 투명도만 바꿈). 바탕은 늘 불투명(유리 금지).
private struct PushedHeaderBar<Tools: View>: View {
    @ObservedObject var header: PushedHeaderModel
    let title: String
    let eyebrow: String?
    let pinnedTitle: Bool
    let background: Color
    let tools: Tools
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.isPresented) private var isPresented
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 44

    /// 뒤로 버튼: 아이폰은 늘 밀어 넣은 화면이고, 아이패드 오른쪽 칸 뿌리(고른 항목)에는 돌아갈 곳이 없다.
    private var showsBack: Bool {
        isPresented || sizeClass == .compact
    }

    var body: some View {
        let progress = pinnedTitle ? 1 : header.progress
        HStack(spacing: Space.m) {
            if showsBack {
                PushedBackButton()
            }
            ZStack(alignment: .leading) {
                if let eyebrow, !pinnedTitle {
                    Text(eyebrow)
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.ink3)
                        .opacity(1 - progress)
                        .accessibilityHidden(progress > 0.5)
                }
                Text(title)
                    .font(Typo.headerInline)
                    .foregroundStyle(Palette.ink)
                    .opacity(progress)
                    .offset(y: (1 - progress) * 6)
                    .accessibilityHidden(progress <= 0.5)
                    .accessibilityAddTraits(.isHeader)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Space.s) {
                tools
            }
        }
        .padding(.horizontal, sizeClass == .regular ? Space.padGutter : Space.l)
        .frame(minHeight: rowHeight)
        .padding(.top, Space.xs)
        .padding(.bottom, Space.xs)
        .background {
            background
                .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Hairline()
                .opacity(pinnedTitle ? header.progress : progress)
        }
        .animation(Motion.collapse, value: header.progress)
    }
}

/// 원형 뒤로 버튼(36, 누르는 영역 44). VoiceOver·UI 테스트 이름 "뒤로".
struct PushedBackButton: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.groupedScreen) private var grouped
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 36

    var body: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: size, height: size)
                .background(Circle().fill(grouped ? Palette.card : Palette.surface))
                .hitArea(vertical: 4, horizontal: 4)
        }
        .buttonStyle(PressScale(scale: 0.9, pressedTint: false))
        .accessibilityLabel("뒤로")
        .keyboardShortcut("[", modifiers: .command)
    }
}

/// 원형 도구 모양(36). Button·ShareLink의 label로 쓴다(HeaderToolButton은 Button 전용이라 공유에는 이것).
struct CircleToolLabel: View {
    private let systemImage: String
    private let enabled: Bool
    @Environment(\.groupedScreen) private var grouped
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 36

    init(systemImage: String, enabled: Bool = true) {
        self.systemImage = systemImage
        self.enabled = enabled
    }

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(enabled ? Palette.ink : Palette.inkDisabled)
            .frame(width: size, height: size)
            .background(Circle().fill(grouped ? Palette.card : Palette.surface))
            .hitArea(vertical: 4, horizontal: 4)
    }
}

// MARK: - 가장자리 밀어 뒤로 가기

/// 내비게이션 막대를 숨기면 UIKit 기본 위임자가 가장자리 밀기를 막는다. 이 화면이 들어 있는 스택의 밀기 위임자를
/// "뿌리가 아니고 전환 중이 아니면 시작"으로 바꿔 살린다. 화면에 보일 때마다 다시 건다(SwiftUI가 되돌릴 수 있어서).
struct SwipeBackEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.attach()
    }

    final class Controller: UIViewController {
        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            attach()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            attach()
        }

        func attach() {
            guard let nav = navigationController, let pop = nav.interactivePopGestureRecognizer else { return }
            pop.isEnabled = true
            if pop.delegate !== SwipeBackDelegate.shared {
                pop.delegate = SwipeBackDelegate.shared
            }
        }
    }
}

/// 가장자리 밀기 위임자(앱 전체 하나). 스택에 화면이 둘 이상이고 전환 중이 아닐 때만 시작한다(뿌리에서 밀어 멈추는 일 방지).
@MainActor
final class SwipeBackDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = SwipeBackDelegate()

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let nav = gestureRecognizer.view?.next as? UINavigationController else { return false }
        return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil
    }
}
