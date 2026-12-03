import SafariServices
import SwiftUI
import WidgetKit

@main
struct TrendRadarApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(Color("AccentColor"))
                .onOpenURL { url in model.handle(url) }
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var snapshot: Snapshot = FeedStore.cached() ?? .empty
    @Published var loading = false
    @Published var tab: Tab = .today
    @Published var reading: ReadingLink?

    enum Tab: Hashable { case today, hot, topics }

    func refresh() async {
        guard !loading else { return }
        loading = true
        let s = await FeedStore.load()
        snapshot = s
        loading = false
        WidgetCenter.shared.reloadAllTimelines()
    }

    func handle(_ url: URL) {
        if url.host == "today" {
            tab = .today
        } else if let target = DeepLink.target(from: url) {
            tab = .hot
            reading = ReadingLink(url: target)
        }
    }

    func open(_ raw: String) {
        guard let u = URL(string: raw), ["https", "http"].contains(u.scheme ?? "") else { return }
        reading = ReadingLink(url: u)
    }
}

struct ReadingLink: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TabView(selection: $model.tab) {
            TodayView()
                .tabItem { Label("오늘", systemImage: "sun.max.fill") }
                .tag(AppModel.Tab.today)
            HotView()
                .tabItem { Label("지금 뜨는", systemImage: "flame.fill") }
                .tag(AppModel.Tab.hot)
            TopicsView()
                .tabItem { Label("추세", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppModel.Tab.topics)
        }
        .sheet(item: $model.reading) { link in
            SafariView(url: link.url).ignoresSafeArea()
        }
        .task { await model.refresh() }
    }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
