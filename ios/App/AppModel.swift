import SwiftUI
import UIKit
import WidgetKit

// 앱 뼈대의 상태(명세 B절, H-4). 탭·시트·경로·딥링크·새로 받기를 여기서만 바꾼다.
// 화면은 이 모델의 메서드(open, select, goToNews …)로만 이동한다.

// MARK: - 탭·시트

enum AppTab: String, Hashable, CaseIterable {
    case briefing, news, trends, saved
}

/// 앱 전체에서 하나뿐인 시트(RootView의 .sheet). 시트 위에 시트가 생길 수 없다.
/// safari는 앱 안 사파리로 여는 주소(X 글 주소는 시트가 아니라 앱 안 X 글 화면 Route.xPost로 연다: AppModel.openURL, LinkRouting).
enum RootSheet: Identifiable {
    case safari(URL), sources

    var id: String {
        switch self {
        case .safari(let url): return "safari|" + url.absoluteString
        case .sources: return "sources"
        }
    }
}

// MARK: - 경로

/// 위·아래로 넘겨 볼 범위. label은 "지금 뜨는", "GitHub", 주제 이름 등 화면에 보이는 이름.
struct PagingScope: Hashable {
    var label: String
    var ids: [String]
}

/// 기술 카드로 가는 참조. 딥링크로 온 것은 id·url·title·source만 있을 수 있다.
struct ItemRef: Hashable {
    var id: String?
    var url: String?
    var title: String?
    var source: String?
    var scope: PagingScope?

    init(id: String? = nil, url: String? = nil, title: String? = nil, source: String? = nil,
         scope: PagingScope? = nil) {
        self.id = id
        self.url = url
        self.title = title
        self.source = source
        self.scope = scope
    }

    /// 피드 항목에서 만든다(title = 화면에 보이는 이름).
    init(item: TrendItem, ex: Explanation?, scope: PagingScope? = nil) {
        self.init(id: item.id, url: item.url, title: ItemText.name(item, ex), source: item.source, scope: scope)
    }
}

struct BriefingRef: Hashable {
    var section: BriefingSection
    var index: Int
}

/// 앱 안 X 글 화면으로 가는 참조. id는 글 번호, url은 공유·피드 요약 찾기에 쓰는 원래 주소.
struct XPostRef: Hashable {
    var id: String
    var url: String?

    init(id: String, url: String? = nil) {
        self.id = id
        self.url = url
    }
}

struct SavedRef: Hashable {
    var id: String
    var scope: PagingScope?

    init(id: String, scope: PagingScope? = nil) {
        self.id = id
        self.scope = scope
    }
}

enum Route: Hashable {
    case item(ItemRef)            // 피드 항목·지난 설명·딥링크
    case briefingItem(BriefingRef)
    case saved(SavedRef)
    case topic(String)            // topic id
    case referenceList
    case xPost(XPostRef)          // 앱 안 X 글 화면(XPostView)

    /// 상세(아이패드 오른쪽 칸에 여는 것)인지. 참고할 것 목록만 왼쪽 칸에 쌓는다.
    var isDetail: Bool {
        if case .referenceList = self { return false }
        return true
    }
}

enum NavColumn { case main, detail }      // compact는 main만
enum NavOrigin { case list, detail }

/// 탭마다의 이동 상태. compact는 main만 쓰고, regular는 main(왼쪽) + selection(오른쪽 뿌리) + detail(오른쪽 스택).
struct NavState: Equatable {
    var main: [AppTab: [Route]] = [:]
    var detail: [AppTab: [Route]] = [:]
    var selection: [AppTab: Route] = [:]
    var autoSelected: Set<AppTab> = []

    /// 크기 전환 보존(B-2).
    /// compact → regular: 스택에서 첫 상세가 오른쪽 뿌리, 그 뒤는 오른쪽 스택, 그 앞은 왼쪽 스택.
    /// regular → compact: 사용자가 고른 오른쪽 뿌리와 오른쪽 스택을 스택 끝에 붙인다(자동 선택은 붙이지 않음).
    mutating func adapt(toRegular: Bool) {
        if toRegular {
            for tab in AppTab.allCases {
                let stack = main[tab] ?? []
                guard let first = stack.firstIndex(where: { $0.isDetail }) else { continue }
                selection[tab] = stack[first]
                detail[tab] = Array(stack[(first + 1)...])
                main[tab] = Array(stack[..<first])
                autoSelected.remove(tab)
            }
        } else {
            for tab in AppTab.allCases {
                var stack = main[tab] ?? []
                if let root = selection[tab], !autoSelected.contains(tab) {
                    stack.append(root)
                    stack.append(contentsOf: detail[tab] ?? [])
                }
                main[tab] = stack
                detail[tab] = []
                selection[tab] = nil
            }
            autoSelected = []
        }
    }
}

enum ResolveResult: Equatable {
    case found(DetailContent), searching, missing
}

enum HighlightTarget: Hashable {
    case headline(Int)            // 0부터
    case briefingRow(BriefingRef)
}

// MARK: - 소식 구간·칩

enum NewsSegment: String, Hashable, CaseIterable {
    case hot, fresh, x

    /// "지금 뜨는" / "새로 나온" / "X 화제"(그냥 "X"는 닫기 기호처럼 보여서 낱말을 붙인다)
    var title: String {
        switch self {
        case .hot: return "지금 뜨는"
        case .fresh: return "새로 나온"
        case .x: return "X 화제"
        }
    }

    /// 구간 Picker에 보이는 구간. X 주소나 열쇠가 없는 빌드(빌드 설정 X_FEED_KEY가 빈 값 등)에서는 X를 아예 뺀다.
    static var shown: [NewsSegment] {
        XFeedStore.isEnabled ? allCases : allCases.filter { $0 != .x }
    }
}

enum NewsFilter: String, Hashable, CaseIterable, Identifiable {
    case all, newToday, github, hackernews, hfModels, papers, geeknews, lobsters, announcements, producthunt, releases

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "전체"
        case .newToday: return "오늘 처음"
        case .github: return "GitHub"
        case .hackernews: return "Hacker News"
        case .hfModels: return "HF 모델"
        case .papers: return "논문"
        case .geeknews: return "GeekNews"
        case .lobsters: return "Lobsters"
        case .announcements: return "공식 발표"
        case .producthunt: return "Product Hunt"
        case .releases: return "릴리스"
        }
    }

    /// 구간마다 보이는 칩(D-2 ③ 순서)
    /// X 구간은 칩이 없다(목록이 하나뿐이고 줄은 피드 항목이 아님).
    static func chips(for segment: NewsSegment) -> [NewsFilter] {
        switch segment {
        case .hot: return [.all, .newToday, .github, .hackernews, .hfModels, .papers]
        case .fresh: return [.all, .geeknews, .lobsters, .announcements, .producthunt, .releases]
        case .x: return []
        }
    }

    /// 칩이 보여 줄 목록. 지금 뜨는 전체 = hot, 오늘 처음 = hot 중 isNew, 출처 칩 = 해당 배열,
    /// 새로 나온 = fresh + releases 최신순(출처 칩은 그중 그 출처). X 구간은 피드 항목이 아니라 늘 빈 배열.
    func items(in snapshot: Snapshot, segment: NewsSegment) -> [TrendItem] {
        if segment == .x { return [] }
        switch self {
        case .all:
            return segment == .hot ? snapshot.list(.hot) : snapshot.freshAndReleases
        case .newToday:
            return snapshot.list(.hot).filter { $0.isNew == true }
        case .github:
            return snapshot.list(.github)
        case .hackernews:
            return snapshot.list(.hackernews)
        case .hfModels:
            return snapshot.list(.hfModels)
        case .papers:
            return snapshot.list(.papers)
        case .geeknews, .lobsters, .announcements, .producthunt, .releases:
            let key = sourceKey ?? rawValue
            return snapshot.freshAndReleases.filter { $0.source == key }
        }
    }

    /// 정렬 기준 한 줄(D-2). `.all`은 구간에 따라 다르므로 segment를 넘긴다(기본 .hot).
    func criteria(count: Int, segment: NewsSegment = .hot) -> String {
        switch self {
        case .all:
            switch segment {
            case .hot: return "출처마다 반응이 큰 것을 4개까지 골라 섞었어요"
            case .fresh: return "올라온 시각 순서"
            case .x: return XText.criteria(nil)
            }
        case .newToday:
            return "지금 뜨는 기술 중 오늘 처음 잡힌 \(count)개예요"
        case .github:
            return "GitHub 트렌딩 · 오늘 늘어난 별이 많은 순서"
        case .hackernews:
            return "Hacker News 첫 화면 · 점수가 높은 순서"
        case .hfModels:
            return "Hugging Face 인기 모델 순서"
        case .papers:
            return "Hugging Face 오늘의 논문 · 추천이 많은 순서"
        case .geeknews, .lobsters, .announcements, .producthunt:
            return "올라온 시각 순서"
        case .releases:
            return "주요 도구 릴리스 · 올라온 시각 순서"
        }
    }

    /// feed.sources[].id·item.source와 같은 출처 이름(실패 표시용). 전체·오늘 처음은 nil.
    var sourceKey: String? {
        switch self {
        case .all, .newToday: return nil
        case .github: return "github"
        case .hackernews: return "hackernews"
        case .hfModels: return "hf-models"
        case .papers: return "papers"
        case .geeknews: return "geeknews"
        case .lobsters: return "lobsters"
        case .announcements: return "announcements"
        case .producthunt: return "producthunt"
        case .releases: return "releases"
        }
    }

    /// 넘기기 범위 이름: 전체면 구간 이름, 그 밖은 칩 이름.
    func scopeLabel(segment: NewsSegment) -> String {
        self == .all ? segment.title : title
    }
}

// MARK: - 기기 기록

/// 이 기기에만 남기는 표시(UserDefaults).
enum SeenMarks {
    private static let freshKey = "seen-fresh-generated-at"
    private static let briefingKey = "opened-briefing-date"

    /// '지난번에 여기까지' 기준: 그때 보던 피드의 generatedAt
    static var lastSeenFreshAt: Date? {
        get { UserDefaults.standard.object(forKey: freshKey) as? Date }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: freshKey)
            } else {
                UserDefaults.standard.removeObject(forKey: freshKey)
            }
        }
    }

    /// 마지막으로 열어 본 브리핑 날짜("2026-12-06")
    static var lastOpenedBriefingDate: String? {
        get { UserDefaults.standard.string(forKey: briefingKey) }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: briefingKey)
            } else {
                UserDefaults.standard.removeObject(forKey: briefingKey)
            }
        }
    }
}

// MARK: - AppModel

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshot: Snapshot = FeedStore.cached() ?? .empty
    @Published private(set) var loading: Bool = false
    /// 첫 받기 단계: .feed = "소식 받는 중", .explain = "설명 붙이는 중", nil = 받는 중 아님
    @Published private(set) var loadStep: FeedPart?
    @Published private(set) var refreshedThisLaunch: Bool = false
    @Published var tab: AppTab = .briefing {
        didSet { tabChanged(from: oldValue) }
    }
    @Published var sheet: RootSheet?
    @Published var nav = NavState()
    @Published private(set) var isRegular: Bool = false
    @Published var newsSegment: NewsSegment = .hot {
        didSet { newsSegmentChanged(from: oldValue) }
    }
    @Published var newsFilter: NewsFilter = .all {
        didSet { if oldValue != newsFilter { reselectAutoNews() } }
    }
    @Published var expandedHeadline: Int?
    @Published var highlight: HighlightTarget?
    @Published private(set) var didFirstAppear: Bool = false
    /// goToNews가 부를 때마다 1 늘어난다. 소식 목록은 이 값이 바뀌면 맨 위로 올린다.
    @Published private(set) var newsResetToken: Int = 0
    /// 브리핑 위젯 머리 줄(today, h·pick 없음)이 올 때마다 1 늘어난다. 브리핑 화면은 이 값이 바뀌면 맨 위로 올린다(B-4).
    @Published private(set) var briefingResetToken: Int = 0
    @Published private var openedBriefingDate: String? = SeenMarks.lastOpenedBriefingDate
    private(set) var refreshTask: Task<Void, Never>?

    /// X 소식(소식 탭 X 구간). 피드와 따로 받고 따로 캐시한다. 주소나 열쇠가 없는 빌드에서는 늘 비어 있다.
    @Published private(set) var xSnapshot: XSnapshot = XFeedStore.cached() ?? .empty
    /// X를 받는 중(당겨서 새로고침은 quiet라 바꾸지 않음)
    @Published private(set) var xLoading: Bool = false
    @Published private(set) var xRefreshedThisLaunch: Bool = false
    private var xTask: Task<Void, Never>?
    private var xAttemptedAt: Date?

    /// 저장함. App이 이것을 environmentObject로 넣는다(아이패드 저장함 자동 선택에 모델도 쓴다).
    let bookmarks: Bookmarks

    private var launchSettled = false
    private var pendingLink: DeepLinkTarget?
    private var finishedParts: Set<FeedPart> = []
    private var firstAppearScheduled = false
    private var highlightToken = 0
    /// 콜드 스타트 예외로 브리핑 탭을 열었을 때 되살렸어야 할 탭. 링크가 onAppear 뒤에 오면 이 탭으로 되돌린다.
    /// 사용자가 탭을 바꾸거나, 첫 받기가 끝나거나, 앱이 백그라운드로 가면 지운다(고정 타이머 없음).
    private var launchTabBeforeBriefing: AppTab?
    /// 콜드 스타트 예외로 연 브리핑 탭을 '열어 봄'으로 기록하는 것을 미루는 중인지.
    /// 뒤늦은 링크로 원래 탭에 돌아가면 사용자는 브리핑을 보지 못했으므로 '새' 배지를 지우지 않는다.
    private var holdsBriefingMark = false

    init() {
        bookmarks = Bookmarks()
        bookmarks.didChange = { [weak self] in
            self?.savedEntriesChanged()
        }
    }

    // MARK: 새로 받기

    /// 새로 받는다. 진행 중이면 그 받기를 기다리고 끝낸다(H-4). 같은 서버 것을 두 번 받지 않는다.
    /// force는 사용자가 직접 요청했다는 표시이고(다시 받기·당겨서 새로고침·refresh 링크), 진행 중인 받기가 없으면 늘 새로 받는다.
    /// quiet면 상태 줄을 '받는 중'으로 바꾸지 않는다(당겨서 새로고침은 시스템 회전 표시만).
    /// 끝나면 바뀐 위젯 kind만 다시 그리게 한다.
    func refresh(force: Bool = false, quiet: Bool = false) async {
        if let running = refreshTask {
            await running.value
            return
        }
        await startRefresh(quiet: quiet).value
    }

    /// 받기를 지금 바로 시작한다(refreshTask가 같은 순간에 채워져 화면이 '찾는 중'으로 바로 그린다).
    private func startRefresh(quiet: Bool) -> Task<Void, Never> {
        let task = Task { [weak self] in
            guard let self else { return }
            await self.performRefresh(quiet: quiet)
        }
        refreshTask = task
        return task
    }

    /// 진행 중인 받기를 기다리고, 이번 실행에서 받은 적이 없으면 새로 시작한다(B-3 4-3단계).
    func awaitRefresh() async {
        if let running = refreshTask {
            await running.value
            return
        }
        if !refreshedThisLaunch {
            await refresh()
        }
    }

    /// 앞으로 올 때(scenePhase .active) 마지막으로 받은 지 10분이 넘었으면 새로 받는다.
    /// 소식 탭 X 구간을 보던 중이면 X도 같은 규칙으로 본다(실패한 뒤면 바로 다시 받음: 인터넷이 다시 연결되어 돌아온 경우).
    func refreshIfStale(now: Date = Date()) {
        if tab == .news, newsSegment == .x { refreshXIfStale(now: now) }
        guard refreshTask == nil else { return }
        guard now.timeIntervalSince(snapshot.fetchedAt) > 10 * 60 else { return }
        Task { await self.refresh() }
    }

    // MARK: X 소식

    /// X 소식을 받는다. 진행 중이면 그 받기를 기다린다. quiet면 상태 줄을 '받는 중'으로 바꾸지 않는다.
    func refreshX(quiet: Bool = false) async {
        guard XFeedStore.isEnabled else { return }
        if let running = xTask {
            await running.value
            return
        }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.performXRefresh(quiet: quiet)
        }
        xTask = task
        await task.value
    }

    /// X 구간이 보일 때·앞으로 올 때: 이번 실행에서 받은 적이 없거나, 지난 받기가 실패했거나, 10분이 넘었으면 받는다.
    /// 서버는 하루 한 번 모으므로 성공한 뒤 10분 안에는 다시 받지 않는다.
    func refreshXIfStale(now: Date = Date()) {
        guard XFeedStore.isEnabled, xTask == nil else { return }
        if xSnapshot.failure == nil, let last = xAttemptedAt, now.timeIntervalSince(last) <= 10 * 60 { return }
        Task { await self.refreshX() }
    }

    private func performXRefresh(quiet: Bool) async {
        xAttemptedAt = Date()
        if !quiet { xLoading = true }
        let result = await XFeedStore.load(keeping: xSnapshot)
        xTask = nil
        xLoading = false
        xRefreshedThisLaunch = true
        xSnapshot = result
        // 아이패드 X 구간: 받은 목록으로 오른쪽 칸 자동 선택을 맞춘다(소식 받기 뒤 refreshAutoSelection과 같은 규칙)
        if isRegular, newsSegment == .x { refreshAutoSelection(.news) }
    }

    private func performRefresh(quiet: Bool) async {
        let before = snapshot
        finishedParts = []
        loadStep = .feed
        if !quiet { loading = true }

        let result = await FeedStore.load(parts: Set(FeedPart.allCases), onProgress: { [weak self] part in
            self?.partFinished(part)
        })

        refreshTask = nil
        refreshedThisLaunch = true
        loading = false
        loadStep = nil
        // 첫 받기가 끝날 때까지 브리핑 탭에 있었으면 콜드 스타트 예외가 굳었다(아래에서 '열어 봄'을 기록).
        launchTabBeforeBriefing = nil
        holdsBriefingMark = false
        snapshot = result
        reloadWidgets(before: before, after: result)

        if launchSettled, tab == .briefing { markBriefingOpened() }
        if isRegular {
            for t in AppTab.allCases { refreshAutoSelection(t) }
        }
    }

    /// 새로 받은 뒤(아이패드): 비어 있으면 첫 항목을 고르고, 자동으로 고른 탭은 그 항목이 새 목록의 첫 항목이 아니게 됐거나
    /// 빠졌으면 새 첫 항목으로 다시 고른다(B-2 4, D-8). 사용자가 고른 탭은 그대로 둔다.
    private func refreshAutoSelection(_ tab: AppTab) {
        guard isRegular else { return }
        guard nav.autoSelected.contains(tab), let current = nav.selection[tab] else {
            autoSelectIfNeeded(tab)
            return
        }
        guard let first = firstRoute(for: tab) else {
            var n = nav
            n.selection[tab] = nil
            n.detail[tab] = []
            n.autoSelected.remove(tab)
            nav = n
            return
        }
        if !Self.sameTarget(current, first) {
            select(first, in: tab, auto: true)
        }
    }

    private func partFinished(_ part: FeedPart) {
        finishedParts.insert(part)
        guard loadStep != nil else { return }
        if !finishedParts.contains(.feed) {
            loadStep = .feed
        } else if !finishedParts.contains(.explain) {
            loadStep = .explain
        } else {
            loadStep = nil
        }
    }

    private func reloadWidgets(before: Snapshot, after: Snapshot) {
        let center = WidgetCenter.shared
        if before.feed?.generatedAt != after.feed?.generatedAt {
            center.reloadTimelines(ofKind: WidgetKinds.hot)
            center.reloadTimelines(ofKind: WidgetKinds.fresh)
        }
        if before.briefing?.date != after.briefing?.date {
            center.reloadTimelines(ofKind: WidgetKinds.briefing)
        }
    }

    // MARK: 처음 실행

    /// RootView가 처음 나타날 때 한 번 부른다. 마지막 탭을 되살리고, 그 사이 온 딥링크를 처리한다.
    /// 딥링크 없이 열었고 아직 열어 보지 않은 새 브리핑이 있으면 브리핑 탭을 연다(B-1).
    func restoreTab(_ stored: AppTab) {
        guard !launchSettled else { return }
        launchSettled = true
        let pending = pendingLink
        pendingLink = nil
        if pending == nil, Features.briefingBadge, hasUnopenedBriefing {
            if stored != .briefing {
                // 링크가 뒤늦게 와서 원래 탭으로 돌아갈 수 있는 동안은 '열어 봄' 기록을 미룬다.
                launchTabBeforeBriefing = stored
                holdsBriefingMark = true
            }
            tab = .briefing
        } else {
            tab = stored
        }
        if let pending { perform(pending) }
    }

    /// 앱이 백그라운드로 갈 때(RootView의 scenePhase). 콜드 스타트 예외로 연 브리핑 탭을 본 채 나갔으면 예외를 굳힌다.
    /// 그래서 홈에서 위젯을 눌러 돌아와도 탭이 저장된 탭으로 바뀌지 않는다.
    func sceneDidEnterBackground() {
        settleLaunchBriefing()
    }

    /// 콜드 스타트 예외가 굳었다(사용자가 브리핑 탭을 봤다): 되돌릴 탭을 지우고 미뤄 둔 '열어 봄'을 기록한다.
    private func settleLaunchBriefing() {
        let held = holdsBriefingMark
        launchTabBeforeBriefing = nil
        holdsBriefingMark = false
        if held { markBriefingOpened() }
    }

    /// 목록이 처음 그려질 때 한 번만 순차 등장하게(AppearIn이 부름).
    func noteFirstAppear() {
        guard !didFirstAppear, !firstAppearScheduled else { return }
        firstAppearScheduled = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            self?.didFirstAppear = true
        }
    }

    // MARK: 딥링크 (B-3)

    func handle(_ url: URL) {
        guard let target = DeepLink.parse(url) else { return }
        guard launchSettled else {
            pendingLink = target
            return
        }
        if sheet != nil {
            // 시트가 떠 있으면 닫고, 닫힌 뒤(sheetDidDismiss) 연다. 고정 지연은 쓰지 않는다.
            pendingLink = target
            sheet = nil
            return
        }
        perform(target)
    }

    func sheetDidDismiss() {
        guard launchSettled, let target = pendingLink else { return }
        pendingLink = nil
        perform(target)
    }

    private func perform(_ target: DeepLinkTarget) {
        // 콜드 스타트에서 링크가 늦게 왔으면 '딥링크 없이 띄움' 예외가 아니었으므로 되살릴 탭으로 돌아간다.
        // 사용자는 브리핑을 보지 못했으므로 미뤄 둔 '열어 봄'은 기록하지 않는다(링크가 브리핑 탭이면 그 이동이 기록함).
        if let back = launchTabBeforeBriefing {
            launchTabBeforeBriefing = nil
            holdsBriefingMark = false
            if case .item = target { tab = back }
        }
        switch target {
        case let .item(id, list, url, title, source):
            let ref = ItemRef(id: id, url: url?.absoluteString, title: title, source: source,
                              scope: linkScope(id: id, list: list))
            openFromLink(.item(ref))
        case let .feed(list, onlyNew):
            let segment: NewsSegment = (list == .fresh || list == .releases) ? .fresh : .hot
            goToNews(segment, filter: onlyNew && segment == .hot ? .newToday : .all)
        case let .briefing(headline, pick):
            var n = nav
            n.main[.briefing] = []
            n.detail[.briefing] = []
            nav = n
            tab = .briefing
            if headline == nil, pick == nil {
                // 머리 줄·작은 크기: 브리핑 탭 맨 위(B-4)
                briefingResetToken += 1
            }
            if let h = headline {
                expandedHeadline = h
                flash(.headline(h))
            }
            if let p = pick {
                // 앱 캐시에 그 번호가 없어도(캐시 없음·위젯보다 옛 브리핑) 카드를 연다. 카드는 받기가 끝날 때까지
                // 회색 자리로 기다리고, 받은 브리핑에도 없으면 '찾지 못했어요'가 된다(조용히 버리지 않음).
                let ref = BriefingRef(section: .tryNow, index: p)
                if content(ref) == nil, refreshTask == nil {
                    _ = startRefresh(quiet: false)
                }
                open(.briefingItem(ref), origin: .list)
            }
        case .refresh:
            tab = .news
            Task { await self.refresh(force: true) }
        }
    }

    /// 넘기기 범위: 앱의 list 목록(서버 순서)에 그 id가 있으면 그 목록 전체, 없으면 그 항목 하나.
    private func linkScope(id: String?, list: FeedListKey?) -> PagingScope? {
        guard let id else { return nil }
        guard let list else { return PagingScope(label: "", ids: [id]) }
        let items = list == .fresh ? snapshot.freshAndReleases : snapshot.list(list)
        guard items.contains(where: { $0.id == id }) else {
            return PagingScope(label: list.label, ids: [id])
        }
        return PagingScope(label: list.label, ids: items.map { $0.id })
    }

    /// 항목 딥링크: 탭을 바꾸지 않는다. compact는 지금 탭 스택에 붙이고(맨 위가 같은 항목이면 그대로),
    /// regular는 지금 탭 오른쪽 뿌리를 바꾼다.
    private func openFromLink(_ route: Route) {
        let t = tab
        if isRegular {
            select(route, in: t)
            return
        }
        var n = nav
        var stack = n.main[t] ?? []
        if let last = stack.last, Self.sameTarget(last, route) { return }
        stack.append(route)
        n.main[t] = stack
        nav = n
    }

    private static func sameTarget(_ a: Route, _ b: Route) -> Bool {
        switch (a, b) {
        case let (.item(x), .item(y)):
            if let i = x.id, let j = y.id { return i == j }
            if let u = x.url, let v = y.url { return u == v }
            return false
        case let (.saved(x), .saved(y)):
            return x.id == y.id
        case let (.xPost(x), .xPost(y)):
            return x.id == y.id
        default:
            return a == b
        }
    }

    // MARK: 이동

    /// 상세를 연다(B-2 여는 곳 규칙). compact는 지금 탭 스택에 쌓는다.
    /// regular: 참고할 것 목록은 왼쪽 스택, 왼쪽 칸에서 연 상세는 오른쪽 뿌리를 바꾸고(오른쪽 스택 비움),
    /// 오른쪽 칸 안에서 연 것은 오른쪽 스택에 쌓는다.
    func open(_ route: Route, origin: NavOrigin) {
        let t = tab
        var n = nav
        if !isRegular || !route.isDetail {
            n.main[t, default: []].append(route)
        } else if origin == .detail {
            n.detail[t, default: []].append(route)
            n.autoSelected.remove(t)
        } else {
            n.selection[t] = route
            n.detail[t] = []
            n.autoSelected.remove(t)
        }
        nav = n
    }

    /// 지금 보고 있는 상세를 다른 상세로 바꾼다(기술 카드의 위·아래 넘기기용).
    /// compact는 스택 맨 위를, regular는 오른쪽 스택 맨 위(비었으면 오른쪽 뿌리)를 바꾼다.
    func replaceCurrent(with route: Route) {
        let t = tab
        var n = nav
        if !isRegular {
            var stack = n.main[t] ?? []
            if stack.isEmpty { stack.append(route) } else { stack[stack.count - 1] = route }
            n.main[t] = stack
        } else if var stack = n.detail[t], !stack.isEmpty {
            stack[stack.count - 1] = route
            n.detail[t] = stack
        } else {
            n.selection[t] = route
            n.autoSelected.remove(t)
        }
        nav = n
    }

    func binding(_ tab: AppTab, _ column: NavColumn) -> Binding<[Route]> {
        Binding(
            get: { [weak self] in
                guard let self else { return [] }
                switch column {
                case .main: return self.nav.main[tab] ?? []
                case .detail: return self.nav.detail[tab] ?? []
                }
            },
            set: { [weak self] newValue in
                guard let self else { return }
                var n = self.nav
                switch column {
                case .main: n.main[tab] = newValue
                case .detail: n.detail[tab] = newValue
                }
                self.nav = n
            }
        )
    }

    /// 아이패드 오른쪽 뿌리를 바꾼다(오른쪽 스택은 비움). compact에서는 아무것도 하지 않는다.
    func select(_ route: Route?, in tab: AppTab, auto: Bool = false) {
        guard isRegular else { return }
        var n = nav
        n.selection[tab] = route
        n.detail[tab] = []
        if auto, route != nil {
            n.autoSelected.insert(tab)
        } else {
            n.autoSelected.remove(tab)
        }
        nav = n
    }

    /// 목록의 줄이 아이패드에서 고른 줄인지(항목은 id·주소로, 저장본은 id로 비교).
    func isSelected(_ route: Route, in tab: AppTab) -> Bool {
        guard isRegular, let current = nav.selection[tab] else { return false }
        return Self.sameTarget(current, route)
    }

    /// 아이패드 오른쪽 칸이 비어 있으면 첫 항목을 고른다(B-2, D-8).
    func autoSelectIfNeeded(_ tab: AppTab) {
        guard isRegular, nav.selection[tab] == nil, let route = firstRoute(for: tab) else { return }
        select(route, in: tab, auto: true)
    }

    private func firstRoute(for tab: AppTab) -> Route? {
        switch tab {
        case .news:
            if newsSegment == .x {
                // X 구간: 첫 X 글(목록과 같은 순서·같은 id 겹침 처리)
                guard let post = XPostList.unique(xSnapshot.feed?.items ?? []).first else { return nil }
                return .xPost(XPostRef(post: post))
            }
            let items = newsFilter.items(in: snapshot, segment: newsSegment)
            guard let first = items.first else { return nil }
            let scope = PagingScope(label: newsFilter.scopeLabel(segment: newsSegment), ids: items.map { $0.id })
            return .item(ItemRef(item: first, ex: snapshot.explanation(first), scope: scope))
        case .briefing:
            guard let b = snapshot.briefing else { return nil }
            if !b.tryNow.isEmpty { return .briefingItem(BriefingRef(section: .tryNow, index: 0)) }
            if !b.watch.isEmpty { return .briefingItem(BriefingRef(section: .watch, index: 0)) }
            if !b.reference.isEmpty { return .briefingItem(BriefingRef(section: .reference, index: 0)) }
            return nil
        case .trends:
            let topics = snapshot.feed?.topics ?? []
            let rising = topics.first(where: { topic in
                if case .up = TopicMath.trend(topic) { return true }
                return false
            })
            guard let topic = rising ?? topics.first else { return nil }
            return .topic(topic.id)
        case .saved:
            let toView = bookmarks.entries
                .filter { !Features.savedDone || $0.doneAt == nil }
                .sorted { $0.savedAt > $1.savedAt }
            if let first = toView.first {
                return .saved(SavedRef(id: first.id, scope: PagingScope(label: "볼 것", ids: toView.map { $0.id })))
            }
            // '볼 것'이 비고 '다 본 것'만 있으면 그 첫 줄(오른쪽 칸이 빈 채로 시작하지 않게. 순서는 저장함 화면과 같음)
            guard Features.savedDone else { return nil }
            let done = bookmarks.entries
                .filter { $0.doneAt != nil }
                .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
            guard let first = done.first else { return nil }
            return .saved(SavedRef(id: first.id, scope: PagingScope(label: "다 본 것", ids: done.map { $0.id })))
        }
    }

    /// 자동으로 고른 소식 줄은 구간·칩이 바뀌면 새 목록의 첫 줄로 다시 고른다(사용자가 고른 줄은 그대로).
    /// 고른 것이 없으면(앞 목록이 비었음) 새 목록의 첫 줄을 고른다. 오른쪽 칸이 빈 채로 남지 않게. X 구간은 첫 X 글.
    private func reselectAutoNews() {
        guard isRegular else { return }
        if nav.autoSelected.contains(.news) {
            var n = nav
            n.selection[.news] = nil
            n.detail[.news] = []
            n.autoSelected.remove(.news)
            nav = n
        }
        autoSelectIfNeeded(.news)
    }

    /// 화면 크기 종류가 바뀔 때(RootView가 horizontalSizeClass로 부름).
    func setRegular(_ regular: Bool) {
        guard regular != isRegular else { return }
        var n = nav
        n.adapt(toRegular: regular)
        nav = n
        isRegular = regular
        if regular {
            for t in AppTab.allCases { autoSelectIfNeeded(t) }
        }
    }

    /// 앱의 모든 바깥 링크가 지나는 곳. http(s)만 연다. 어디서 열지는 LinkRouting 규칙 하나가 정한다.
    /// 모두 앱 안에서 끝낸다: X 글 주소는 앱 안 X 글 화면(Route.xPost)을 상세로 열고(origin: 누른 칸, B-2 여는 곳 규칙),
    /// 그 밖은 앱 안 사파리 시트로 연다. X 앱·시스템 사파리로 넘기지 않는다.
    func openURL(_ raw: String, origin: NavOrigin = .detail) {
        guard let url = LinkRouting.webURL(raw) else { return }
        switch LinkRouting.destination(url) {
        case .inApp:
            sheet = .safari(url)
        case .xPost(let id):
            open(.xPost(XPostRef(id: id, url: url.absoluteString)), origin: origin)
        }
    }

    func showSources() {
        sheet = .sources
    }

    // MARK: 내용 찾기

    /// 기술 카드 내용 찾기(B-3 4단계): 피드(id → 주소) → 지난 설명 → 받는 중이면 searching → missing.
    func resolve(_ ref: ItemRef) -> ResolveResult {
        if let item = snapshot.findItem(id: ref.id, url: ref.url) {
            return .found(.feed(item, snapshot.explanation(item)))
        }
        if let ex = pastExplanation(id: ref.id, url: ref.url) {
            return .found(.past(ex))
        }
        if !refreshedThisLaunch || refreshTask != nil {
            return .searching
        }
        return .missing
    }

    private func pastExplanation(id: String?, url: String?) -> Explanation? {
        guard let items = snapshot.explain?.items else { return nil }
        if let id, let ex = items[id] { return ex }
        guard let url = Clean.text(url) else { return nil }
        return items.values.first(where: { $0.url == url })
    }

    func content(_ ref: BriefingRef) -> DetailContent? {
        guard let b = snapshot.briefing else { return nil }
        switch ref.section {
        case .tryNow:
            guard b.tryNow.indices.contains(ref.index) else { return nil }
            return .briefing(ref, .pick(b.tryNow[ref.index]), date: b.date)
        case .watch:
            guard b.watch.indices.contains(ref.index) else { return nil }
            return .briefing(ref, .note(b.watch[ref.index]), date: b.date)
        case .reference:
            guard b.reference.indices.contains(ref.index) else { return nil }
            return .briefing(ref, .note(b.reference[ref.index]), date: b.date)
        }
    }

    // MARK: 탭을 바꾸는 이동

    /// 소식 탭의 구간·칩으로 간다. 스택을 비우고 맨 위로(newsResetToken).
    func goToNews(_ segment: NewsSegment, filter: NewsFilter) {
        var n = nav
        n.main[.news] = []
        n.detail[.news] = []
        if isRegular {
            n.selection[.news] = nil
            n.autoSelected.remove(.news)
        }
        nav = n
        newsSegment = segment
        newsFilter = NewsFilter.chips(for: segment).contains(filter) ? filter : .all
        tab = .news
        newsResetToken += 1
        autoSelectIfNeeded(.news)
    }

    /// 브리핑 탭으로 간다. 스택을 비우고, 대상 줄로 스크롤해 1.2초 비춘다(스크롤은 BriefingView가 highlight를 보고 함).
    func goToBriefing(_ target: HighlightTarget?) {
        var n = nav
        n.main[.briefing] = []
        n.detail[.briefing] = []
        nav = n
        tab = .briefing
        if case .headline(let h)? = target {
            expandedHeadline = h
        }
        if case .briefingRow(let ref)? = target, isRegular {
            select(.briefingItem(ref), in: .briefing)
        }
        flash(target)
    }

    /// 비춤 대상을 정하고, 비춤이 끝나면(1.2초 + 여유) 지운다.
    private func flash(_ target: HighlightTarget?) {
        highlightToken += 1
        highlight = target
        guard target != nil else { return }
        let token = highlightToken
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((Motion.highlightSeconds + 0.4) * 1_000_000_000))
            guard let self, self.highlightToken == token else { return }
            self.highlight = nil
        }
    }

    // MARK: 본 것 기록

    /// '지난번에 여기까지' 기준을 지금 피드의 generatedAt으로 기록한다(D-2-2의 세 시점에서만 부름).
    func markFreshSeen() {
        guard Features.seenDivider, let generated = TimeText.date(snapshot.feed?.generatedAt) else { return }
        SeenMarks.lastSeenFreshAt = generated
    }

    func markBriefingOpened() {
        guard let date = snapshot.briefing?.date, date != openedBriefingDate else { return }
        SeenMarks.lastOpenedBriefingDate = date
        openedBriefingDate = date
    }

    /// 아직 열어 보지 않은 새 브리핑이 있는지(briefing.date != 마지막으로 열어 본 날짜)
    var hasUnopenedBriefing: Bool {
        guard let date = snapshot.briefing?.date else { return false }
        return date != openedBriefingDate
    }

    // MARK: 속성 변화

    private func tabChanged(from old: AppTab) {
        // (b) 새로 나온 구간을 보던 중에 다른 탭으로 갈 때
        if old == .news, tab != .news, newsSegment == .fresh { markFreshSeen() }
        // 콜드 스타트 예외로 연 브리핑 탭을 사용자가 보고 다른 탭으로 옮겼다(뒤늦은 링크의 되돌리기는 perform이 먼저 풀어 둠).
        if tab != old, old == .briefing { settleLaunchBriefing() }
        if tab == .briefing, launchSettled, !holdsBriefingMark { markBriefingOpened() }
        if tab != old {
            autoSelectIfNeeded(tab)
        }
    }

    /// 저장함이 바뀐 뒤(Bookmarks.didChange). 아이패드에서 고른 저장본이 지워졌으면 선택을 비우고 첫 줄을 다시 고른다.
    private func savedEntriesChanged() {
        guard isRegular else { return }
        if case .saved(let ref)? = nav.selection[.saved], !bookmarks.contains(id: ref.id) {
            var n = nav
            n.selection[.saved] = nil
            n.detail[.saved] = []
            n.autoSelected.remove(.saved)
            nav = n
        }
        autoSelectIfNeeded(.saved)
    }

    private func newsSegmentChanged(from old: NewsSegment) {
        guard old != newsSegment else { return }
        // (a) 새로 나온 구간을 보던 중에 지금 뜨는으로 바꿀 때
        if old == .fresh, tab == .news { markFreshSeen() }
        // X 구간은 칩이 없으므로 고른 칩을 그대로 둔다(돌아오면 보던 칩 그대로). 다른 구간에 없는 칩이면 '전체'.
        if newsSegment != .x, !NewsFilter.chips(for: newsSegment).contains(newsFilter) {
            newsFilter = .all
        }
        reselectAutoNews()
    }
}
