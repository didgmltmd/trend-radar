import SwiftUI

// 탭 뼈대(명세 B-2, H-4). 아이폰(compact)은 탭마다 NavigationStack 하나,
// 아이패드(regular)는 형제 NavigationStack 두 개(왼쪽 목록 | 세로 구분선 | 오른쪽 상세). 스택을 중첩하지 않는다.
// 화면 파일은 navigationDestination을 따로 달지 않는다(여기 TabShell이 한 번만 단다).
// 개편 v3: 시스템 탭 막대·큰 제목을 쓰지 않는다. 탭 뿌리 머리는 ScrollHeader.swift(tabRootTitle), 떠 있는 알약 탭바와
// 그 아래 여백(tabBarClearance)은 Shell.swift. 탭 4개는 RootView가 모두 살려 두고 보이기만 바꾼다.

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
        .zoomNamespaceRoot()   // 줌 전환(I5) 네임스페이스: 이 탭의 목록과 밀어 넣은 화면이 함께 쓴다(C_Zoom.swift)
    }

    private var compact: some View {
        NavigationStack(path: model.binding(tab, .main)) {
            list()
                .tabBarClearance()
                .screenChrome(grouped: grouped)
                .navigationDestination(for: Route.self) { route in
                    RouteView(route: route)
                }
        }
        .environment(\.navOrigin, .list)
    }

    private var regular: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                NavigationStack(path: model.binding(tab, .main)) {
                    list()
                        .tabBarClearance()
                        .screenChrome(grouped: grouped)
                        .navigationDestination(for: Route.self) { route in
                            RouteView(route: route)
                        }
                }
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

// MARK: - RouteView

/// 경로 하나를 화면으로. 기술 카드(.item/.briefingItem/.saved) → DetailView, 주제 → TopicDetailView, 참고 목록 → ReferenceListView,
/// X 글 → XPostView(앱 안 X 글 화면).
/// 주제 상세는 허브 화면이라 회색 바탕(grouped), 나머지(기술 카드·참고 목록)는 흰 바탕이다.
struct RouteView: View {
    let route: Route
    @Environment(\.horizontalSizeClass) private var sizeClass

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
        // 아이폰은 밀어 넣은 화면에서 탭바가 숨는다. 아이패드는 늘 보이므로 아래 내용이 가리지 않게 비운다.
        .tabBarClearance(sizeClass == .regular)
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
    /// TabShell이 탭 뿌리에, RouteView가 밀어 넣은 화면에 붙인다(탭 뿌리는 막대를 숨기고 머리 막대가 같은 바탕을 쓴다).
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

private struct ScreenGutter: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.insideCard) private var insideCard

    func body(content: Content) -> some View {
        content.padding(.horizontal, insideCard ? Space.l : (sizeClass == .regular ? Space.padGutter : Space.gutter))
    }
}
