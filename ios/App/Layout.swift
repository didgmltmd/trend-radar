import SwiftUI

// 탭 뼈대(명세 B-2, H-4). 아이폰(compact)은 탭마다 NavigationStack 하나,
// 아이패드(regular)는 형제 NavigationStack 두 개(왼쪽 목록 | 세로 구분선 | 오른쪽 상세). 스택을 중첩하지 않는다.
// 화면 파일은 navigationDestination을 따로 달지 않는다(여기 TabShell이 한 번만 단다).
// 탭 뿌리의 제목 막대 규칙(아이폰 큰 제목, 아이패드는 막대 숨김)도 여기 한 곳(tabRootTitle)에 둔다.

// MARK: - 환경 값

struct NavOriginKey: EnvironmentKey {
    static let defaultValue: NavOrigin = .list
}

/// 이 화면이 들어 있는 탭(TabShell이 넣는다). 줄의 '고른 줄' 표시에 쓴다.
struct AppTabKey: EnvironmentKey {
    static let defaultValue: AppTab = .briefing
}

/// SectionCard 안인지(SectionCard가 넣는다). screenGutter가 카드 안 들임(16)으로 바뀐다.
struct InsideCardKey: EnvironmentKey {
    static let defaultValue = false
}

/// 회색 바탕(grouped) 화면 안인지(screenChrome(grouped: true)가 넣는다). EmptyState 버튼 바탕이 card로 바뀐다.
struct GroupedScreenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 이 화면이 아이패드 왼쪽 칸(.list)에 있는지 오른쪽 칸(.detail)에 있는지. open(_:origin:)에 넘긴다.
    var navOrigin: NavOrigin {
        get { self[NavOriginKey.self] }
        set { self[NavOriginKey.self] = newValue }
    }

    /// 이 화면이 들어 있는 탭
    var appTab: AppTab {
        get { self[AppTabKey.self] }
        set { self[AppTabKey.self] = newValue }
    }

    /// SectionCard 안
    var insideCard: Bool {
        get { self[InsideCardKey.self] }
        set { self[InsideCardKey.self] = newValue }
    }

    /// 회색 바탕 화면 안(screenChrome(grouped: true))
    var groupedScreen: Bool {
        get { self[GroupedScreenKey.self] }
        set { self[GroupedScreenKey.self] = newValue }
    }
}

// MARK: - TabShell

struct TabShell<ListContent: View>: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let tab: AppTab
    private let singleColumn: Bool
    private let grouped: Bool
    private let list: () -> ListContent

    /// singleColumn: 아이패드에서도 한 칸으로 보일 때(저장함이 비었을 때). 오른쪽에 고른 것이 있으면 두 칸을 유지한다.
    /// grouped: 목록 칸(탭 뿌리)을 회색 바탕 + 카드로 짜는 허브 화면(브리핑·추세). 밀어 넣은 화면은 RouteView가 정한다.
    init(tab: AppTab, singleColumn: Bool = false, grouped: Bool = false,
         @ViewBuilder list: @escaping () -> ListContent) {
        self.tab = tab
        self.singleColumn = singleColumn
        self.grouped = grouped
        self.list = list
    }

    /// 탭 뿌리에서 horizontalSizeClass로 가른다(B-2 4).
    private var showsTwoColumns: Bool {
        sizeClass == .regular && (!singleColumn || model.nav.selection[tab] != nil)
    }

    var body: some View {
        Group {
            if showsTwoColumns {
                regular
            } else {
                compact
            }
        }
        .environment(\.appTab, tab)
    }

    private var compact: some View {
        NavigationStack(path: model.binding(tab, .main)) {
            list()
                .screenChrome(grouped: grouped)
                .navigationDestination(for: Route.self) { route in
                    RouteView(route: route)
                }
        }
        .tabBarChrome()
        .environment(\.navOrigin, .list)
    }

    private var regular: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                NavigationStack(path: model.binding(tab, .main)) {
                    list()
                        .screenChrome(grouped: grouped)
                        .navigationDestination(for: Route.self) { route in
                            RouteView(route: route)
                        }
                }
                .tabBarChrome()
                .frame(width: Self.leftWidth(geo.size.width))
                .environment(\.navOrigin, .list)

                Hairline(axis: .vertical)
                    .ignoresSafeArea(edges: .vertical)

                NavigationStack(path: model.binding(tab, .detail)) {
                    rightRoot
                        .navigationDestination(for: Route.self) { route in
                            RouteView(route: route)
                        }
                }
                .tabBarChrome()
                .frame(maxWidth: .infinity)
                .environment(\.navOrigin, .detail)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear { model.autoSelectIfNeeded(tab) }
    }

    /// 오른쪽 칸 뿌리 = nav.selection[tab]. 고를 것이 없으면(목록 0건·받기 실패) 빈 칸 대신 레이더 기호를 둔다(B-2 4).
    @ViewBuilder
    private var rightRoot: some View {
        if let route = model.nav.selection[tab] {
            RouteView(route: route)
                .id(route)
        } else {
            DetailPlaceholder()
        }
    }

    /// 왼쪽 칸 폭 = min(max(360, 창 폭 × 0.38), 460)
    private static func leftWidth(_ total: CGFloat) -> CGFloat {
        min(max(360, total * 0.38), 460)
    }
}

/// 아이패드 오른쪽 칸에 고를 항목이 없을 때. 이 자리에 맞는 문구가 D-7에 없어 기호만 둔다(지어내지 않음).
/// 받는 중이면 레이더 쓸기(C-6 sweep, 빈 화면의 받는 중), 아니면 정지 고리(C-7 4번). 장식이라 VoiceOver에서 숨긴다.
private struct DetailPlaceholder: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .title) private var ringSize: CGFloat = 64

    var body: some View {
        ZStack {
            Palette.canvas
                .ignoresSafeArea()
            if model.loading || !model.refreshedThisLaunch {
                RadarSweep(size: ringSize)
            } else {
                RadarRings(size: ringSize, color: Palette.ink3)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 탭 뿌리 제목 막대

/// 탭 뿌리(브리핑·소식·추세·저장함)가 제목 막대를 숨기는지. 한 규칙을 tabRootTitle과 화면(소식·저장함의 검색 칸·편집 버튼 자리)이 함께 쓴다.
/// 아이패드(regular) + iPadOS 18 이상: 탭 막대가 위에 떠 있어 큰 제목이 그려지지 않고, 제목 막대 줄과 빈 큰 제목 줄(약 100pt)만
/// 남는다. 그래서 막대를 숨긴다. 아이폰(compact)과 iPadOS 17(탭 막대가 아래)은 큰 제목을 그대로 둔다.
enum TabRootChrome {
    static func hidesBar(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        guard sizeClass == .regular else { return false }
        if #available(iOS 18.0, *) { return true }
        return false
    }

    /// 막대를 숨겼을 때 탭 막대 아래에서 첫 줄까지 두는 간격
    static let topSpacing: CGFloat = Space.s
}

extension View {
    /// 탭 뿌리 제목. 아이폰: navigationTitle + 큰 제목. 아이패드(TabRootChrome.hidesBar): 제목 막대를 숨기고 내용이 탭 막대 바로
    /// 아래(topSpacing 8)에서 시작한다. 제목은 그대로 달아 둔다(밀어 넣은 화면의 뒤로 버튼·VoiceOver 화면 이름).
    /// 숨긴 막대 대신 위 안전 영역 + 8을 화면 바탕색(grouped면 회색)으로 덮어(불투명, C-3) 스크롤한 글이 탭 막대 뒤로 비치지 않게 하고,
    /// 소식 탭 고정 머리는 그 바로 아래(검색 칸을 스크롤 위에 고정한 아이패드에서는 검색 칸 아래)에 붙는다
    /// (8은 안전 영역에 더하므로 당겨서 새로고침·맨 위로 올리기·빈 화면 가운데도 그 아래 기준).
    /// 밀어 넣은 화면(RouteView)은 이 규칙을 받지 않아 제목 막대를 그대로 가진다. 화면 바탕(screenChrome) 안쪽에서 건다(groupedScreen을 읽음).
    func tabRootTitle(_ title: String) -> some View {
        modifier(TabRootTitle(title: title))
    }
}

private struct TabRootTitle: ViewModifier {
    let title: String
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.groupedScreen) private var grouped

    private var hides: Bool {
        TabRootChrome.hidesBar(sizeClass)
    }

    func body(content: Content) -> some View {
        // 같은 뷰 구조에 값만 바꿔 건다(크기 종류가 바뀌어도 화면 상태가 갈리지 않게).
        // 덮개는 높이 0 줄을 안전 영역 위 끝(= 위 안전 영역 + 8, safeAreaPadding 안쪽)에 두고 위로만 넓혀 그 영역을 정확히 덮는다.
        content
            .overlay(alignment: .top) {
                if hides {
                    Color.clear
                        .frame(height: 0)
                        .background {
                            (grouped ? Palette.grouped : Palette.canvas)
                                .ignoresSafeArea(edges: .top)
                        }
                        .accessibilityHidden(true)
                }
            }
            .safeAreaPadding(.top, hides ? TabRootChrome.topSpacing : 0)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(hides ? .inline : .large)
            .toolbar(hides ? .hidden : .automatic, for: .navigationBar)
    }
}

// MARK: - RouteView

/// 경로 하나를 화면으로. 기술 카드(.item/.briefingItem/.saved) → DetailView, 주제 → TopicDetailView, 참고 목록 → ReferenceListView,
/// X 글 → XPostView(앱 안 X 글 화면).
/// 주제 상세는 허브 화면이라 회색 바탕(grouped), 나머지(기술 카드·참고 목록)는 흰 바탕이다.
struct RouteView: View {
    let route: Route

    var body: some View {
        Group {
            switch route {
            case .item, .briefingItem, .saved:
                DetailView(route: route)
            case .topic(let id):
                TopicDetailView(topicID: id)
            case .referenceList:
                ReferenceListView()
            case .xPost(let ref):
                XPostView(ref: ref)
            }
        }
        .screenChrome(grouped: grouped)
    }

    private var grouped: Bool {
        if case .topic = route { return true }
        return false
    }
}

// MARK: - 읽기 폭

/// 본문 최대 폭(기본 680)으로 가운데 정렬한다.
struct ReadableColumn<Content: View>: View {
    private let maxWidth: CGFloat
    private let content: Content

    init(maxWidth: CGFloat = Space.readable, @ViewBuilder content: () -> Content) {
        self.maxWidth = maxWidth
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - 구분선

/// 1px(= 1 / displayScale) 구분선, hairline 색.
struct Hairline: View {
    private let axis: Axis
    @Environment(\.displayScale) private var displayScale

    init(axis: Axis = .horizontal) {
        self.axis = axis
    }

    private var thickness: CGFloat {
        1 / max(displayScale, 1)
    }

    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(width: axis == .vertical ? thickness : nil,
                   height: axis == .horizontal ? thickness : nil)
            .accessibilityHidden(true)
    }
}

// MARK: - 좌우 여백·화면 바탕

extension View {
    /// 화면 좌우 여백: 아이폰 20, 아이패드(regular) 24. SectionCard 안(insideCard)이면 카드 안 들임 16.
    /// 목록 줄(FeedRow·BriefRow·SavedRow·TopicRow·HeadlineItem)과 SkeletonRows는 이 여백을 스스로 넣는다.
    func screenGutter() -> some View {
        modifier(ScreenGutter())
    }

    /// 허브 화면 카드 바깥 좌우: 아이폰·아이패드 모두 16(허브 화면은 아이패드에서도 좁은 왼쪽 칸 360~460에 있다).
    /// SectionCard가 스스로 넣는다.
    func cardMargin() -> some View {
        padding(.horizontal, Space.l)
    }

    /// 허브 화면에서 카드 밖 글(상태 줄·각주)의 좌우 = cardMargin 16 + 카드 안 들임 16 = 32. 카드 안 글과 세로줄이 맞는다.
    func cardGutter() -> some View {
        padding(.horizontal, Space.l + Space.l)
    }

    /// 화면 바탕과 제목 막대: 불투명(C-3). grouped면 회색 허브 바탕(Palette.grouped), 아니면 canvas.
    /// TabShell이 탭 뿌리에, RouteView가 밀어 넣은 화면에 붙인다. 탭 막대는 여기서 건드리지 않는다(TabShell이 한 번 건다).
    func screenChrome(grouped: Bool = false) -> some View {
        let fill = grouped ? Palette.grouped : Palette.canvas
        return self
            .background {
                fill
                    .ignoresSafeArea()
            }
            .toolbarBackground(fill, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.groupedScreen, grouped)
    }
}

private extension View {
    /// 탭 막대: 어느 화면에서나 canvas 불투명. TabShell의 NavigationStack마다 한 번만 건다
    /// (화면 바탕을 따르면 회색 허브 화면에서 흰 화면을 밀어 넣을 때 탭 막대 색이 바뀐다).
    func tabBarChrome() -> some View {
        self
            .toolbarBackground(Palette.canvas, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
    }
}

private struct ScreenGutter: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.insideCard) private var insideCard

    func body(content: Content) -> some View {
        content.padding(.horizontal, insideCard ? Space.l : (sizeClass == .regular ? Space.padGutter : Space.gutter))
    }
}
