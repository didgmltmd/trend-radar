import SwiftUI

// 탭 뿌리 스크롤 머리(개편 v3 명세 1장). 시스템 큰 제목·내비게이션 막대 대신 쓴다(iOS 26에서 큰 제목이 안 그려지고 자리만 남던 문제).
//
// 짜임(위에서 아래로):
//   [머리 막대: 안전 영역 아래 끝에 고정, 불투명]  위 줄(작은 글씨: 날짜 등) ↔ 접히면 작은 탭 이름(17) · 레이더 핑 · 오른쪽 원형 도구 버튼(36)
//   [보조 줄(선택): 머리 막대 안, 늘 고정]         검색 칸 등(accessory)
//   [스크롤 내용 첫 줄 = ScrollHeaderTitle]          큰 탭 이름(28 굵게). 스크롤하면 막대 뒤로 들어가고, 막대는 접힌 머리(작은 이름 + 아래 구분선)로 바뀐다.
//
// 접힘 정도(0…1)는 iOS 18이면 ScrollView의 onScrollGeometryChange(scrollHeaderSource), 17이거나 List면
// ScrollHeaderTitle의 GeometryReader(전역 좌표로 막대 아래 끝과 큰 이름의 거리)로 정한다.
// 고정해서 붙일 보조 줄(소식의 구간·칩)은 LazyVStack(pinnedViews: [.sectionHeaders])의 Section 머리로 두면 막대 바로 아래에 붙는다.
// 그때 막대 구분선은 stickyBelow: true로 끈다(보조 줄이 자기 아래 구분선을 가짐).

// MARK: - 접힘 상태

/// 머리 하나의 접힘 정도. TabRootHeader가 만들고 환경(scrollHeaderModel)으로 큰 이름 줄·스크롤 출처에 넘긴다.
/// 매 프레임 바뀌는 값은 1/20 단위로 끊어 바뀔 때만 알린다(머리만 다시 그림).
final class ScrollHeaderModel: ObservableObject {
    @Published private(set) var progress: CGFloat = 0
    /// 머리 막대 아래 끝(전역 y)
    var barBottom: CGFloat = .nan
    /// 큰 이름 줄 높이(접힘 1이 되는 거리)
    private(set) var titleHeight: CGFloat = 40
    /// iOS 18 스크롤 출처가 붙어 있으면 GeometryReader 값은 쓰지 않는다
    private var usesScrollSource = false

    func titleMoved(_ frame: CGRect) {
        titleHeight = max(frame.height, 1)
        guard !usesScrollSource, barBottom.isFinite else { return }
        set((barBottom - frame.minY) / titleHeight)
    }

    func scrolled(_ offset: CGFloat) {
        usesScrollSource = true
        set(offset / titleHeight)
    }

    private func set(_ raw: CGFloat) {
        let clamped = min(max(raw, 0), 1)
        let stepped = (clamped * 20).rounded() / 20
        if stepped != progress { progress = stepped }
    }
}

struct ScrollHeaderModelKey: EnvironmentKey {
    static var defaultValue: ScrollHeaderModel? { nil }
}

struct ScrollHeaderTitleTextKey: EnvironmentKey {
    static var defaultValue: String { "" }
}

extension EnvironmentValues {
    /// 지금 탭 뿌리 머리의 접힘 상태(TabRootHeader가 넣는다)
    var scrollHeaderModel: ScrollHeaderModel? {
        get { self[ScrollHeaderModelKey.self] }
        set { self[ScrollHeaderModelKey.self] = newValue }
    }

    /// 지금 탭 뿌리의 이름(ScrollHeaderTitle이 읽는다)
    var scrollHeaderTitle: String {
        get { self[ScrollHeaderTitleTextKey.self] }
        set { self[ScrollHeaderTitleTextKey.self] = newValue }
    }
}

/// 같은 탭을 다시 누르면 이 자리(큰 이름 줄)로 올린다.
enum ScrollHeaderAnchor: Hashable {
    case top
}

// MARK: - 붙이는 법

extension View {
    /// 탭 뿌리 머리. 내비게이션 막대를 숨기고 머리 막대를 위 안전 영역 아래에 붙인다. 화면은 스크롤 내용 맨 위에 ScrollHeaderTitle()을 둔다.
    /// - eyebrow: 위 줄 작은 글씨(nil이면 오늘 날짜 "12월 11일 목요일")
    /// - search: 주면 오른쪽에 돋보기 도구가 생기고, 누르면 머리 아래에 검색 칸이 고정된다(검색어가 있으면 계속 보임)
    /// - stickyBelow: 막대 바로 아래에 고정 보조 줄(Section 머리)이 붙는 화면이면 true(막대 구분선을 끔)
    /// - tools: 오른쪽 원형 도구 버튼들(HeaderToolButton·HeaderTextButton)
    /// - accessory: 막대 안 아래쪽에 늘 고정할 보조 줄(세그먼트 등). 스크롤과 함께 들어가야 하면 Section 머리로 둔다.
    ///
    ///     .tabRootTitle("소식", search: $query, stickyBelow: true) {
    ///         HeaderToolButton("넘겨 보기", systemImage: "rectangle.stack") { … }
    ///     }
    func tabRootTitle(_ title: String, eyebrow: String? = nil, search: Binding<String>? = nil,
                      searchPrompt: String = "찾기", stickyBelow: Bool = false) -> some View {
        modifier(TabRootHeader(title: title, eyebrow: eyebrow, search: search, searchPrompt: searchPrompt,
                               stickyBelow: stickyBelow, tools: EmptyView(), accessory: EmptyView()))
    }

    func tabRootTitle<Tools: View>(_ title: String, eyebrow: String? = nil, search: Binding<String>? = nil,
                                   searchPrompt: String = "찾기", stickyBelow: Bool = false,
                                   @ViewBuilder tools: () -> Tools) -> some View {
        modifier(TabRootHeader(title: title, eyebrow: eyebrow, search: search, searchPrompt: searchPrompt,
                               stickyBelow: stickyBelow, tools: tools(), accessory: EmptyView()))
    }

    func tabRootTitle<Tools: View, Accessory: View>(_ title: String, eyebrow: String? = nil, search: Binding<String>? = nil,
                                                    searchPrompt: String = "찾기", stickyBelow: Bool = false,
                                                    @ViewBuilder tools: () -> Tools,
                                                    @ViewBuilder accessory: () -> Accessory) -> some View {
        modifier(TabRootHeader(title: title, eyebrow: eyebrow, search: search, searchPrompt: searchPrompt,
                               stickyBelow: stickyBelow, tools: tools(), accessory: accessory()))
    }

    /// 탭 뿌리의 ScrollView에 붙인다. iOS 18은 onScrollGeometryChange로 머리 접힘을 정한다(17은 아무것도 하지 않고 ScrollHeaderTitle이 정함).
    func scrollHeaderSource() -> some View {
        modifier(ScrollHeaderSource())
    }

    /// refreshable 대신 쓴다. 당겨서 새로고침하는 동안 머리의 레이더 핑이 돌고, 끝나면 가벼운 햅틱(I12·I13).
    func headerRefreshable(_ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(HeaderRefreshable(action: action))
    }
}

// MARK: - 큰 이름 줄

/// 스크롤 내용 맨 위에 두는 큰 탭 이름(28 굵게). 이름은 tabRootTitle이 환경으로 넘긴다. 같은 탭을 다시 누르면 이 줄로 올라온다.
/// 좌우 여백은 화면 여백(screenGutter)과 같아 머리 막대의 위 줄과 세로줄이 맞는다.
struct ScrollHeaderTitle: View {
    @Environment(\.scrollHeaderTitle) private var title
    @Environment(\.scrollHeaderModel) private var header

    init() {}

    var body: some View {
        Text(title)
            .font(Typo.headerTitle)
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .screenGutter()
            .padding(.bottom, Space.s)
            .accessibilityAddTraits(.isHeader)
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
            .id(ScrollHeaderAnchor.top)
    }
}

// MARK: - 머리 막대

/// 머리 막대(재사용 부품). 탭 뿌리는 tabRootTitle로 붙이고, 직접 만든 접히는 머리가 필요한 화면(기술 카드 등)은 이것을 바로 쓴다.
/// progress 0 = 펼침(위 줄 보임, 구분선 없음), 1 = 접힘(작은 이름 + 아래 구분선). 바탕은 늘 불투명(유리 금지).
/// 높이는 접힘과 상관없이 같다(위 줄과 작은 이름을 겹쳐 두고 투명도만 바꿈).
struct ScrollHeader<Tools: View, Accessory: View>: View {
    private let title: String
    private let eyebrow: String
    private let progress: CGFloat
    private let refreshing: Bool
    private let background: Color
    private let showsHairline: Bool
    private let tools: Tools
    private let accessory: Accessory
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 44

    init(title: String, eyebrow: String, progress: CGFloat, refreshing: Bool = false,
         background: Color = Palette.canvas, showsHairline: Bool = true,
         @ViewBuilder tools: () -> Tools, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.eyebrow = eyebrow
        self.progress = progress
        self.refreshing = refreshing
        self.background = background
        self.showsHairline = showsHairline
        self.tools = tools()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.s) {
                ZStack(alignment: .leading) {
                    Text(eyebrow)
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.ink3)
                        .opacity(1 - progress)
                        .accessibilityHidden(progress > 0.5)
                    Text(title)
                        .font(Typo.headerInline)
                        .foregroundStyle(Palette.ink)
                        .opacity(progress)
                        .offset(y: (1 - progress) * 6)
                        .accessibilityHidden(progress <= 0.5)
                        .accessibilityAddTraits(.isHeader)
                }
                .lineLimit(1)
                RadarPing(active: refreshing)
                Spacer(minLength: Space.s)
                HStack(spacing: Space.s) {
                    tools
                }
            }
            .screenGutter()
            .frame(minHeight: rowHeight)
            accessory
        }
        .padding(.top, Space.xs)
        .background {
            background
                .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Hairline()
                .opacity(showsHairline ? progress : 0)
        }
        .animation(Motion.collapse, value: progress)
    }
}

// MARK: - 도구 버튼

/// 머리 오른쪽 원형 도구 버튼(36, 기호). 바탕은 회색 면(회색 허브 화면에서는 card). 누르는 영역은 44로 넓힌다.
///
///     HeaderToolButton("출처 현황", systemImage: "antenna.radiowaves.left.and.right") { model.showSources() }
struct HeaderToolButton: View {
    private let label: String
    private let systemImage: String
    private let action: () -> Void
    @Environment(\.groupedScreen) private var grouped
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 36

    init(_ label: String, systemImage: String, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: size, height: size)
                .background(Circle().fill(grouped ? Palette.card : Palette.surface))
                .hitArea(vertical: 4, horizontal: 4)
        }
        .buttonStyle(PressScale(scale: 0.92, pressedTint: false))
        .accessibilityLabel(label)
    }
}

/// 머리 오른쪽 글자 도구 버튼(높이 36 알약: 편집·완료·삭제·취소). role이 destructive면 빨강.
struct HeaderTextButton: View {
    private let title: String
    private let role: ButtonRole?
    private let action: () -> Void
    @Environment(\.groupedScreen) private var grouped
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 36

    init(_ title: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.action = action
    }

    var body: some View {
        Button(role: role, action: action) {
            Text(title)
                .font(Typo.rowSub.weight(.semibold))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(height: height)
                .background(Capsule().fill(grouped ? Palette.card : Palette.surface))
                .hitArea(vertical: 4)
        }
        .buttonStyle(PressScale(scale: 0.95, pressedTint: false))
    }

    private var foreground: Color {
        guard isEnabled else { return Palette.inkDisabled }
        return role == .destructive ? Color.red : Palette.accent
    }
}

// MARK: - 붙이는 수식어

private struct TabRootHeader<Tools: View, Accessory: View>: ViewModifier {
    let title: String
    let eyebrow: String?
    let search: Binding<String>?
    let searchPrompt: String
    let stickyBelow: Bool
    let tools: Tools
    let accessory: Accessory

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var shell: ShellState
    @Environment(\.appTab) private var tab
    @Environment(\.groupedScreen) private var grouped
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 참조만 쥔다(지켜보지 않음): 접힘이 바뀌어도 화면 전체가 아니라 BarView만 다시 그려진다.
    @State private var header = ScrollHeaderModel()
    @State private var searchOpen = false

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .environment(\.scrollHeaderModel, header)
                .environment(\.scrollHeaderTitle, title)
                .safeAreaInset(edge: .top, spacing: 0) {
                    bar
                }
                // 같은 탭 다시 누르기: 큰 이름 줄로 올린다(머리가 펼쳐짐)
                .onChange(of: shell.topToken(tab)) { _, _ in
                    withAnimation(reduceMotion ? nil : Motion.slide) {
                        proxy.scrollTo(ScrollHeaderAnchor.top, anchor: .top)
                    }
                }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: shell.refreshCount(tab))
        // 밀어 넣은 화면의 뒤로 버튼·VoiceOver 화면 이름으로 쓰인다
        .navigationTitle(title)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var bar: some View {
        BarView(header: header,
                title: title,
                eyebrow: eyebrow ?? Self.today(),
                refreshing: model.loading || shell.isRefreshing(tab),
                background: grouped ? Palette.grouped : Palette.canvas,
                showsHairline: !stickyBelow || searchShown) {
            if search != nil {
                HeaderToolButton(searchShown ? "찾기 닫기" : "찾기",
                                 systemImage: searchShown ? "xmark" : "magnifyingglass") {
                    toggleSearch()
                }
            }
            tools
        } accessory: {
            VStack(spacing: 0) {
                if let search, searchShown {
                    SearchField(text: search, prompt: searchPrompt, autofocus: searchOpen)
                        .screenGutter()
                        .padding(.bottom, Space.s)
                        .transition(.opacity)
                }
                accessory
            }
        }
        .background {
            // 막대 아래 끝(전역 y)을 머리 상태에 알린다(iOS 17·List의 접힘 계산)
            GeometryReader { geo in
                let bottom = geo.frame(in: .global).maxY
                Color.clear
                    .onAppear { header.barBottom = bottom }
                    .onChange(of: bottom) { _, newValue in header.barBottom = newValue }
            }
        }
    }

    /// 검색 칸이 보이는지: 돋보기를 눌러 열었거나 검색어가 남아 있으면
    private var searchShown: Bool {
        guard let search else { return false }
        return searchOpen || !search.wrappedValue.isEmpty
    }

    private func toggleSearch() {
        withAnimation(reduceMotion ? Motion.fade : Motion.collapse) {
            if searchShown {
                if let search { search.wrappedValue = "" }
                searchOpen = false
            } else {
                searchOpen = true
            }
        }
    }

    /// "12월 11일 목요일"
    private static func today() -> String {
        Date().formatted(.dateTime.month().day().weekday(.wide).locale(Locale(identifier: "ko_KR")))
    }
}

/// 머리 상태(header)를 지켜보며 ScrollHeader를 그린다. 접힘이 바뀔 때 머리 막대만 다시 그려진다.
private struct BarView<Tools: View, Accessory: View>: View {
    @ObservedObject var header: ScrollHeaderModel
    let title: String
    let eyebrow: String
    let refreshing: Bool
    let background: Color
    let showsHairline: Bool
    let tools: Tools
    let accessory: Accessory

    init(header: ScrollHeaderModel, title: String, eyebrow: String, refreshing: Bool, background: Color,
         showsHairline: Bool, @ViewBuilder tools: () -> Tools, @ViewBuilder accessory: () -> Accessory) {
        _header = ObservedObject(wrappedValue: header)
        self.title = title
        self.eyebrow = eyebrow
        self.refreshing = refreshing
        self.background = background
        self.showsHairline = showsHairline
        self.tools = tools()
        self.accessory = accessory()
    }

    var body: some View {
        ScrollHeader(title: title, eyebrow: eyebrow, progress: header.progress, refreshing: refreshing,
                     background: background, showsHairline: showsHairline) {
            tools
        } accessory: {
            accessory
        }
    }
}

private struct ScrollHeaderSource: ViewModifier {
    @Environment(\.scrollHeaderModel) private var header

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top
                } action: { _, offset in
                    header?.scrolled(offset)
                }
        } else {
            content
        }
    }
}

private struct HeaderRefreshable: ViewModifier {
    let action: @Sendable () async -> Void
    @EnvironmentObject private var shell: ShellState
    @Environment(\.appTab) private var tab

    func body(content: Content) -> some View {
        let shell = shell
        let tab = tab
        let action = action
        return content.refreshable {
            await shell.beginRefresh(tab)
            await action()
            await shell.endRefresh(tab)
        }
    }
}
