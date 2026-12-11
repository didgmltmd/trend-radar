import SafariServices
import SwiftUI

// 앱 시작점(명세 B절, H-4). 탭 4개(개편 v3: 직접 만든 알약 탭바), 앱 전체에서 하나뿐인 시트, 크기 종류·앞뒤 전환·딥링크를 여기서 모델에 넘긴다.

@main
struct TrendRadarApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.bookmarks)
                .tint(Palette.accent)
                .onOpenURL { url in
                    model.handle(url)
                }
        }
    }
}

/// 뼈대(개편 v3 명세 1장). 시스템 TabView 대신 탭 4개를 모두 살려 둔 채 고른 탭만 보이고(스크롤 위치·경로·검색어가 그대로 남음),
/// 아래 가운데에 떠 있는 알약 탭바(FloatingTabBar)를 띄운다. 가려진 탭은 누르기·VoiceOver·배경 루프(tabIsActive)에서 빠진다.
/// 아이폰에서 밀어 넣은 화면(기술 카드·X 글 등)이 열려 있으면 탭바가 아래로 숨는다. 아이패드(regular)는 늘 보인다.
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @StateObject private var shell = ShellState()
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    /// 마지막 탭(처음 실행은 브리핑)
    @SceneStorage("tab") private var storedTab: AppTab = .briefing

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let active = model.tab == tab
                tabContent(tab)
                    .environment(\.tabIsActive, active)
                    .opacity(active ? 1 : 0)
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    .zIndex(active ? 1 : 0)
            }
        }
        .overlay(alignment: .bottom) {
            GeometryReader { geo in
                FloatingTabBar(hidden: tabBarHidden,
                               bottomGap: geo.safeAreaInsets.bottom > 0
                                   ? TabBarMetrics.bottomGapWithIndicator
                                   : TabBarMetrics.bottomGapWithoutIndicator)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            // 글자판이 올라와도 탭바는 화면 아래에 그대로(글자판 뒤로 가려짐)
            .ignoresSafeArea(.keyboard)
        }
        // 저장 비행(I4): 탭바 저장함 아이콘 자리로 북마크가 날아간다
        .overlayPreferenceValue(SavedIconAnchorKey.self) { anchor in
            SaveFlightLayer(target: anchor, barHidden: tabBarHidden)
        }
        .environmentObject(shell)
        // 앱 전체에서 단 하나의 시트(B-2 2). 닫힌 뒤 대기 중인 딥링크를 처리한다.
        .sheet(item: $model.sheet, onDismiss: {
            model.sheetDidDismiss()
        }) { sheet in
            sheetContent(sheet)
                .environmentObject(model)
                .environmentObject(bookmarks)
                .environmentObject(shell)
        }
        .onAppear {
            model.setRegular(sizeClass == .regular)
            model.restoreTab(storedTab)
        }
        .onChange(of: sizeClass) { _, newValue in
            model.setRegular(newValue == .regular)
        }
        .onChange(of: model.tab) { _, newValue in
            storedTab = newValue
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                model.refreshIfStale()
            case .background:
                // (c) 새로 나온 구간을 보던 중에 앱이 백그라운드로 갈 때(D-2-2)
                if model.tab == .news, model.newsSegment == .fresh {
                    model.markFreshSeen()
                }
                // 콜드 스타트 예외로 연 브리핑 탭을 본 채 나가면 예외를 굳힌다(위젯으로 돌아와도 탭이 바뀌지 않게).
                model.sceneDidEnterBackground()
            default:
                break
            }
        }
        .task {
            await model.refresh()
        }
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        switch tab {
        case .briefing: BriefingView()
        case .news: NewsView()
        case .trends: TrendsView()
        case .saved: SavedView()
        }
    }

    /// 아이폰에서 지금 탭에 밀어 넣은 화면이 있으면 탭바를 숨긴다.
    private var tabBarHidden: Bool {
        sizeClass != .regular && !(model.nav.main[model.tab] ?? []).isEmpty
    }

    @ViewBuilder
    private func sheetContent(_ sheet: RootSheet) -> some View {
        switch sheet {
        case .safari(let url):
            SafariView(url: url)
                .ignoresSafeArea()
        case .sources:
            SourcesSheet()
                .presentationDetents([.medium, .large])
        }
    }
}

/// 앱 안 사파리. X 글 주소는 여기로 오지 않고 앱 안 X 글 화면으로 간다(AppModel.openURL → LinkRouting, X 로그인 벽 때문).
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
