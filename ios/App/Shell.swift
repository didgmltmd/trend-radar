import SwiftUI

// 앱 뼈대(개편 v3 명세 1장): 떠 있는 알약 탭바, 뼈대 상태(ShellState), 저장 비행(SaveFlight), 탭바 아래 여백.
// 시스템 TabView·탭 막대를 쓰지 않는다. RootView(TrendRadarApp.swift)가 탭 4개를 모두 살려 둔 채 보이기만 바꾸고(스크롤 위치·경로 유지),
// 그 위 아래 가운데에 FloatingTabBar를 띄운다. 데이터·탐색 상태는 그대로 AppModel이 가진다(여기는 화면 쪽 상태만).

// MARK: - 탭 이름·기호 (화면 쪽 읽기 전용)

extension AppTab {
    /// 탭 이름. 탭바 버튼의 VoiceOver 이름이자 UI 테스트가 누르는 이름이다.
    var title: String {
        switch self {
        case .briefing: return "브리핑"
        case .news: return "소식"
        case .trends: return "추세"
        case .saved: return "저장함"
        }
    }

    /// SF Symbol 이름. 고른 탭은 symbolVariant(.fill)로 채운다(채운 모양이 없는 기호는 그대로).
    var symbol: String {
        switch self {
        case .briefing: return "sunrise"
        case .news: return "dot.radiowaves.left.and.right"
        case .trends: return "chart.line.uptrend.xyaxis"
        case .saved: return "bookmark"
        }
    }
}

// MARK: - 뼈대 상태

/// 화면 쪽 뼈대 상태. RootView가 만들어 environmentObject로 넣는다. AppModel 동작은 건드리지 않는다.
/// - 같은 탭 다시 누르기 → 맨 위로(topToken)
/// - 당겨서 새로고침 중인 탭(머리의 레이더 핑)과 끝난 횟수(햅틱)
/// - 저장 비행(flights)과 도착 뒤 저장함 아이콘 통통(savedBounce)·성공 햅틱(successTick)
@MainActor
final class ShellState: ObservableObject {
    @Published private(set) var topTokens: [AppTab: Int] = [:]
    @Published private(set) var refreshing: Set<AppTab> = []
    @Published private(set) var refreshDone: [AppTab: Int] = [:]
    @Published private(set) var flights: [SaveFlightItem] = []
    @Published private(set) var savedBounce = 0
    @Published private(set) var successTick = 0

    // 맨 위로

    func scrollToTop(_ tab: AppTab) {
        topTokens[tab, default: 0] += 1
    }

    func topToken(_ tab: AppTab) -> Int {
        topTokens[tab] ?? 0
    }

    // 새로고침

    func beginRefresh(_ tab: AppTab) {
        refreshing.insert(tab)
    }

    func endRefresh(_ tab: AppTab) {
        refreshing.remove(tab)
        refreshDone[tab, default: 0] += 1
    }

    func isRefreshing(_ tab: AppTab) -> Bool {
        refreshing.contains(tab)
    }

    func refreshCount(_ tab: AppTab) -> Int {
        refreshDone[tab] ?? 0
    }

    // 저장 비행

    /// 전역 좌표 point(저장 버튼 가운데)에서 탭바 저장함 아이콘으로 북마크를 날린다. 보통은 .saveFlight(when:)이 부른다.
    func launchSaveFlight(from point: CGPoint) {
        // 한꺼번에 많이 날지 않게(빠르게 여러 번 눌러도 4개까지)
        if flights.count >= 4 { flights.removeFirst() }
        flights.append(SaveFlightItem(start: point))
    }

    /// 비행이 끝났다(또는 탭바가 숨어 있어 날지 않았다). 저장함 아이콘 통통 + 성공 햅틱.
    func flightLanded(_ id: UUID) {
        flights.removeAll { $0.id == id }
        savedBounce += 1
        successTick += 1
    }
}

struct SaveFlightItem: Identifiable, Equatable {
    let id = UUID()
    let start: CGPoint
}

// MARK: - 치수

enum TabBarMetrics {
    /// 알약 높이 60(명세 1장)
    static let height: CGFloat = 60
    /// 알약 안쪽 여백(강조 캡슐과 알약 가장자리 사이)
    static let inset: CGFloat = 6
    /// 좌우 여백 20
    static let sideMargin: CGFloat = 20
    /// 아이패드(regular) 최대 폭 420
    static let maxWidth: CGFloat = 420
    /// 홈 표시줄이 있는 기기에서 안전 영역 아래 끝과 알약 사이 / 없는 기기(홈 버튼)에서 화면 끝과 알약 사이
    static let bottomGapWithIndicator: CGFloat = 4
    static let bottomGapWithoutIndicator: CGFloat = 12
    /// 목록 맨 아래가 탭바에 가리지 않게 비워 둘 높이(알약 + 위아래 틈). tabBarClearance가 쓴다.
    static let clearance: CGFloat = height + 24
    /// 탭바가 숨을 때 아래로 미끄러지는 거리
    static let hiddenOffset: CGFloat = 140
}

// MARK: - 탭바 아래 여백

extension View {
    /// 목록 맨 아래 내용이 떠 있는 탭바에 가리지 않게 아래 안전 여백(safeAreaInset)을 둔다. 스크롤 내용은 그 뒤로 지나간다.
    /// TabShell이 탭 뿌리에, RouteView가 아이패드(탭바가 늘 보임)의 밀어 넣은 화면에 붙인다. 아이폰의 밀어 넣은 화면은 탭바가 숨으므로 붙이지 않는다.
    func tabBarClearance(_ active: Bool = true) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear
                .frame(height: active ? TabBarMetrics.clearance : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - 떠 있는 알약 탭바

/// 화면 아래 가운데에 뜬 알약(명세 1장). 높이 60, 좌우 여백 20, 모서리 완전 둥금, 불투명 raised 바탕 + 부드러운 그림자(유리 금지).
/// 고른 탭 뒤 강조 캡슐(accentSoft)이 미끄러져 옮겨 가고(matchedGeometryEffect), 누른 아이콘은 통통 튄다(symbolEffect .bounce).
/// 같은 탭을 다시 누르면: 밀어 넣은 화면이 있으면 뿌리로, 아니면 맨 위로(ShellState.topToken → 머리가 펼쳐짐).
/// 브리핑에 아직 열어 보지 않은 새 브리핑이 있으면 아이콘 옆 작은 signal 점. 저장 비행이 도착하면 저장함 아이콘이 통통.
/// VoiceOver: 버튼 이름 = 탭 이름, 고른 탭은 .isSelected, 새 브리핑은 값("새 브리핑")으로 읽는다.
struct FloatingTabBar: View {
    let hidden: Bool
    let bottomGap: CGFloat
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var shell: ShellState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace
    /// 강조 캡슐이 있는 탭. model.tab을 따라가되 따로 애니메이션을 건다(탭 내용 바꿈까지 애니메이션되지 않게).
    @State private var lit: AppTab?
    @State private var bounces: [AppTab: Int] = [:]
    @State private var selectTick = 0

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                item(tab)
            }
        }
        .padding(TabBarMetrics.inset)
        .frame(height: TabBarMetrics.height)
        .frame(maxWidth: sizeClass == .regular ? TabBarMetrics.maxWidth : CGFloat.infinity)
        .background {
            Capsule()
                .fill(Palette.raised)
                .overlay {
                    Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5)
                }
                .elevation(Elevation.float)
        }
        .padding(.horizontal, TabBarMetrics.sideMargin)
        .padding(.bottom, bottomGap)
        // 밀어 넣은 화면에서는 아래로 미끄러져 숨는다(움직임 줄이기면 제자리에서 페이드)
        .offset(y: hidden && !reduceMotion ? TabBarMetrics.hiddenOffset : 0)
        .opacity(hidden ? 0 : 1)
        .animation(reduceMotion ? Motion.fade : Motion.slide, value: hidden)
        .allowsHitTesting(!hidden)
        .accessibilityHidden(hidden)
        // 큰 글자에서도 알약 높이(60)를 지킨다. 더 큰 글자는 길게 눌러 크게 보기(Large Content Viewer)로 읽는다.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: selectTick)
        .sensoryFeedback(.success, trigger: shell.successTick)
        .onChange(of: model.tab) { _, newValue in
            withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
                lit = newValue
            }
        }
    }

    private var showsBriefingDot: Bool {
        Features.briefingBadge && model.hasUnopenedBriefing
    }

    private func item(_ tab: AppTab) -> some View {
        let selected = model.tab == tab
        let highlighted = (lit ?? model.tab) == tab
        let bounce = (bounces[tab] ?? 0) + (tab == .saved ? shell.savedBounce : 0)
        let dot = tab == .briefing && showsBriefingDot
        let spokenValue: String = dot ? "새 브리핑" : ""
        return Button {
            select(tab)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.symbol)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.system(size: 19, weight: .semibold))
                    .symbolEffect(.bounce, value: bounce)
                    .frame(height: 24)
                    .overlay(alignment: .topTrailing) {
                        if dot {
                            Circle()
                                .fill(Palette.signal)
                                .frame(width: 7, height: 7)
                                .overlay(Circle().strokeBorder(Palette.raised, lineWidth: 1.5))
                                .offset(x: 5, y: -1)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    // 저장 비행의 도착 자리(저장함 아이콘)
                    .anchorPreference(key: SavedIconAnchorKey.self, value: .bounds) { anchor in
                        tab == .saved ? anchor : nil
                    }
                Text(tab.title)
                    .font(Typo.tabLabel)
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Palette.accent : Palette.ink3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if highlighted {
                    Capsule()
                        .fill(Palette.accentSoft)
                        .matchedGeometryEffect(id: "tab.highlight", in: namespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale(scale: 0.94, pressedTint: false))
        .accessibilityLabel(tab.title)
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.symbol)
        }
    }

    private func select(_ tab: AppTab) {
        bounces[tab, default: 0] += 1
        selectTick += 1
        if model.tab == tab {
            // 같은 탭 다시: 밀어 넣은 화면이 있으면 뿌리로(시스템 탭바와 같은 동작), 아니면 맨 위로 + 머리 펼침
            if !(model.nav.main[tab] ?? []).isEmpty {
                let path = model.binding(tab, .main)
                path.wrappedValue = []
            } else {
                shell.scrollToTop(tab)
            }
        } else {
            model.tab = tab
        }
    }
}

// MARK: - 저장 비행

/// 탭바 저장함 아이콘의 자리(FloatingTabBar가 anchorPreference로 올린다).
struct SavedIconAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// 저장 버튼(북마크)에 붙인다. saved가 false → true로 바뀌면 이 버튼 자리에서 탭바 저장함 아이콘으로 북마크가 날아가고(I4),
    /// 도착하면 저장함 아이콘이 통통 튀며 성공 햅틱이 한 번 난다. 탭바가 숨은 화면(아이폰의 기술 카드)에서는 날지 않고 햅틱만.
    /// 움직임 줄이기면 날지 않고 도착 자리에서 짧게 나타났다 사라진다.
    ///
    ///     Button { bookmarks.toggle(...) } label: { Image(systemName: saved ? "bookmark.fill" : "bookmark") }
    ///         .saveFlight(when: saved)
    ///
    /// 버튼 밖(밀어서 저장 등)에서는 ShellState.launchSaveFlight(from:)에 전역 좌표를 직접 넘긴다.
    func saveFlight(when saved: Bool) -> some View {
        modifier(SaveFlightSource(saved: saved))
    }
}

private struct SaveFlightSource: ViewModifier {
    let saved: Bool
    @EnvironmentObject private var shell: ShellState

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geo in
                    let frame = geo.frame(in: .global)
                    Color.clear
                        .onChange(of: saved) { old, new in
                            guard new, !old else { return }
                            shell.launchSaveFlight(from: CGPoint(x: frame.midX, y: frame.midY))
                        }
                }
            }
    }
}

/// 날아가는 북마크들을 그리는 층. RootView가 overlayPreferenceValue(SavedIconAnchorKey)로 맨 위에 둔다. 누르기를 막지 않는다.
struct SaveFlightLayer: View {
    let target: Anchor<CGRect>?
    let barHidden: Bool
    @EnvironmentObject private var shell: ShellState

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let end = target.map { rect -> CGPoint in
                let r = proxy[rect]
                return CGPoint(x: r.midX, y: r.midY)
            }
            ForEach(shell.flights) { flight in
                if let end, !barHidden {
                    SaveFlightView(start: CGPoint(x: flight.start.x - origin.x, y: flight.start.y - origin.y), end: end) {
                        shell.flightLanded(flight.id)
                    }
                } else {
                    // 탭바가 숨어 있으면 날 곳이 없다: 바로 도착 처리(햅틱만)
                    Color.clear
                        .frame(width: 0, height: 0)
                        .onAppear { shell.flightLanded(flight.id) }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 북마크 하나의 비행. 가로는 easeOut, 세로는 easeIn으로 따로 움직여 포물선을 그리고, 다가가며 작아진다.
private struct SaveFlightView: View {
    let start: CGPoint
    let end: CGPoint
    let landed: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var movedX = false
    @State private var movedY = false
    @State private var visible = true

    var body: some View {
        let from = reduceMotion ? end : start
        Image(systemName: "bookmark.fill")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Palette.onAccent)
            .frame(width: 34, height: 34)
            .background(Circle().fill(Palette.accent))
            .elevation(Elevation.raised)
            .scaleEffect(movedY && !reduceMotion ? 0.45 : 1)
            .opacity(visible ? 1 : 0)
            .position(from)
            .offset(x: movedX ? end.x - from.x : 0)
            .offset(y: movedY ? end.y - from.y : 0)
            .onAppear(perform: fly)
    }

    private func fly() {
        if reduceMotion {
            // 날지 않고 도착 자리에서 짧게 보였다가 사라진다
            withAnimation(Motion.fade.delay(0.25)) {
                visible = false
            } completion: {
                landed()
            }
            return
        }
        let seconds = Motion.flightSeconds
        withAnimation(.easeOut(duration: seconds)) {
            movedX = true
        }
        withAnimation(.easeIn(duration: seconds)) {
            movedY = true
        } completion: {
            landed()
        }
        withAnimation(.easeIn(duration: 0.12).delay(seconds - 0.1)) {
            visible = false
        }
    }
}
