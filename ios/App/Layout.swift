import SwiftUI

// 탭 뼈대(명세 B-2, H-4). 아이폰(compact)은 탭마다 NavigationStack 하나,
// 아이패드(regular)는 형제 NavigationStack 두 개(왼쪽 목록 | 세로 구분선 | 오른쪽 상세). 스택을 중첩하지 않는다.
// 화면 파일은 navigationDestination을 따로 달지 않는다(여기 TabShell이 한 번만 단다).

// MARK: - 환경 값

struct NavOriginKey: EnvironmentKey {
    static let defaultValue: NavOrigin = .list
}

/// 이 화면이 들어 있는 탭(TabShell이 넣는다). 줄의 '고른 줄' 표시에 쓴다.
struct AppTabKey: EnvironmentKey {
    static let defaultValue: AppTab = .briefing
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
}

// MARK: - TabShell

struct TabShell<ListContent: View>: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let tab: AppTab
    private let singleColumn: Bool
    private let list: () -> ListContent

    /// singleColumn: 아이패드에서도 한 칸으로 보일 때(저장함이 비었을 때). 오른쪽에 고른 것이 있으면 두 칸을 유지한다.
    init(tab: AppTab, singleColumn: Bool = false, @ViewBuilder list: @escaping () -> ListContent) {
        self.tab = tab
        self.singleColumn = singleColumn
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
                .screenChrome()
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
                        .screenChrome()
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

/// 경로 하나를 화면으로. 기술 카드(.item/.briefingItem/.saved) → DetailView, 주제 → TopicDetailView, 참고 목록 → ReferenceListView.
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
            }
        }
        .screenChrome()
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
    /// 화면 좌우 여백: 아이폰 20, 아이패드(regular) 24.
    /// 목록 줄(FeedRow·BriefRow·SavedRow·TopicRow·HeadlineItem)과 SkeletonRows는 이 여백을 스스로 넣는다.
    func screenGutter() -> some View {
        modifier(ScreenGutter())
    }

    /// 화면 바탕과 제목 막대: 불투명 canvas(C-3). TabShell이 탭 뿌리와 밀어 넣은 화면에 붙인다.
    func screenChrome() -> some View {
        self
            .background {
                Palette.canvas
                    .ignoresSafeArea()
            }
            .toolbarBackground(Palette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

private struct ScreenGutter: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content.padding(.horizontal, sizeClass == .regular ? Space.padGutter : Space.gutter)
    }
}
