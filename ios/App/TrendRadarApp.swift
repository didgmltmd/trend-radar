import SafariServices
import SwiftUI
import WidgetKit

@main
struct TrendRadarApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var bookmarks = Bookmarks()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(bookmarks)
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
    @Published var detail: DetailRequest?

    enum Tab: Hashable { case today, hot, fresh, topics, saved }

    func show(_ item: TrendItem, saved: Explanation? = nil) {
        detail = DetailRequest(item: item, saved: saved)
    }

    /// 위젯에서 누른 원문 주소로 항목을 찾아 설명을 연다. 못 찾으면 원문을 연다.
    private func item(forURL url: URL) -> TrendItem? {
        guard let f = snapshot.feed else { return nil }
        let all = f.hot + (f.github ?? []) + (f.hackernews ?? []) + (f.hfModels ?? []) + (f.papers ?? []) + (f.fresh ?? [])
        return all.first { $0.url == url.absoluteString }
    }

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
            if let found = item(forURL: target) {
                show(found)
            } else {
                reading = ReadingLink(url: target)
            }
        }
    }

    func open(_ raw: String) {
        guard let u = URL(string: raw), ["https", "http"].contains(u.scheme ?? "") else { return }
        reading = ReadingLink(url: u)
    }
}

struct DetailRequest: Identifiable {
    let item: TrendItem
    let saved: Explanation?
    var id: String { item.id }
}

struct ReadingLink: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks

    var body: some View {
        TabView(selection: $model.tab) {
            TodayView()
                .tabItem { Label("오늘", systemImage: "sun.max.fill") }
                .tag(AppModel.Tab.today)
            HotView()
                .tabItem { Label("지금 뜨는", systemImage: "flame.fill") }
                .tag(AppModel.Tab.hot)
            FreshView()
                .tabItem { Label("새로 나온", systemImage: "newspaper.fill") }
                .tag(AppModel.Tab.fresh)
            TopicsView()
                .tabItem { Label("추세", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppModel.Tab.topics)
            SavedView()
                .tabItem { Label("저장함", systemImage: "bookmark.fill") }
                .tag(AppModel.Tab.saved)
        }
        .sheet(item: $model.detail) { req in
            ItemDetail(item: req.item, saved: req.saved)
                .environmentObject(model)
                .environmentObject(bookmarks)
                .sheet(item: $model.reading) { link in
                    SafariView(url: link.url).ignoresSafeArea()
                }
        }
        .sheet(item: Binding(get: { model.detail == nil ? model.reading : nil },
                             set: { model.reading = $0 })) { link in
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
