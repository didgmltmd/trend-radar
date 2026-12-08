import SafariServices
import SwiftUI

// 앱 시작점(명세 B절, H-4). 탭 4개, 앱 전체에서 하나뿐인 시트, 크기 종류·앞뒤 전환·딥링크를 여기서 모델에 넘긴다.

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

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    /// 마지막 탭(처음 실행은 브리핑)
    @SceneStorage("tab") private var storedTab: AppTab = .briefing

    var body: some View {
        TabView(selection: $model.tab) {
            BriefingView()
                .tabItem { Label("브리핑", systemImage: "sunrise") }
                .tag(AppTab.briefing)
                .badge(briefingBadge)
            NewsView()
                .tabItem { Label("소식", systemImage: "dot.radiowaves.left.and.right") }
                .tag(AppTab.news)
            TrendsView()
                .tabItem { Label("추세", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.trends)
            SavedView()
                .tabItem { Label("저장함", systemImage: "bookmark") }
                .tag(AppTab.saved)
        }
        // 앱 전체에서 단 하나의 시트(B-2 2). 닫힌 뒤 대기 중인 딥링크를 처리한다.
        .sheet(item: $model.sheet, onDismiss: {
            model.sheetDidDismiss()
        }) { sheet in
            sheetContent(sheet)
                .environmentObject(model)
                .environmentObject(bookmarks)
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

    /// 아직 열어 보지 않은 새 브리핑이 있으면 '새'
    private var briefingBadge: Text? {
        guard Features.briefingBadge, model.hasUnopenedBriefing else { return nil }
        return Text("새")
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
