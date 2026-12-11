import AVKit
import NaturalLanguage
import SwiftUI
import Translation

// 앱 안 X 글 화면(Route.xPost). X 글은 X 앱이나 사파리로 넘기지 않고 여기서 끝낸다(2026-12-08 주인 결정, LinkRouting).
// 본문·사진·영상·인용 글은 앱이 X 공개 임베드 주소에서 바로 받고(XPostLoader → XPostContent), 한국어가 아니면
// 애플 기기 번역(Translation)으로 옮긴다. 원문도 번역도 우리 서버를 거치지 않는다(저장소 원칙 9).
//
// 배치: ① 작성자 줄(사진·이름·@계정·시각) → ② 번역문(주인공) + "기기에서 번역했어요 · 원문 보기" → ③ 사진·영상 →
// ④ 인용 글 카드(누르면 그 글을 이 화면으로) → ⑤ 아티클 카드 → ⑥ 긴 글 안내 → ⑦ 글에 걸린 링크(앱 안 사파리) → ⑧ 반응 수.
// 번역: iOS 18+ 는 화면 안에서 바로(처음 한 번은 시스템이 언어 받기를 묻는다), iOS 17.4~17.x 는 "번역 보기" 버튼이 시스템 번역
// 창을 띄운다, 그보다 낮으면 원문만. 받기에 실패하거나 볼 수 없는 글이면 피드의 한국어 한 줄 요약으로 물러선다.

// MARK: - 목록·참조 도우미

/// X 목록 순서·id 겹침 처리 한 규칙(소식 탭 X 구간 목록과 아이패드 자동 선택이 같이 쓴다).
enum XPostList {
    static func unique(_ posts: [XPost]) -> [XPost] {
        var seen = Set<String>()
        return posts.filter { seen.insert($0.id).inserted }
    }
}

extension XPostRef {
    /// 피드의 X 글에서 만든다. 글 번호는 주소에서 읽고, 읽지 못하면 피드 id.
    init(post: XPost) {
        let raw = Clean.text(post.url)
        self.init(id: raw.flatMap(LinkRouting.xStatusID) ?? post.id, url: raw)
    }
}

// MARK: - 받기

enum XPostLoad: Equatable {
    case loading
    case loaded(XPostContent)
    /// 지웠거나 비공개·정지된 글
    case unavailable
    case failed(LoadFailure)
}

/// X 글 받기(앱 실행 동안만 기억). 같은 글을 다시 열면 다시 받지 않는다.
@MainActor
final class XPostLoader {
    static let shared = XPostLoader()

    private var cache: [String: XPostContent] = [:]
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    func cached(_ id: String) -> XPostContent? {
        cache[id]
    }

    /// 실패 분류는 소식 받기(FeedStore)와 같다: 연결 문제 → offline, 404 → unavailable(볼 수 없는 글), 그 밖 HTTP → server,
    /// 모양이 다름(빈 객체 포함) → decode.
    func load(_ id: String) async -> XPostLoad {
        if let hit = cache[id] { return .loaded(hit) }
        guard let url = XPostContent.requestURL(id: id) else { return .unavailable }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { return .failed(.server) }
            if http.statusCode == 404 { return .unavailable }
            guard http.statusCode == 200 else { return .failed(.server) }
            switch XPostContent.parse(data: data) {
            case .post(let post):
                cache[id] = post
                return .loaded(post)
            case .unavailable:
                return .unavailable
            case .invalid:
                return .failed(.decode)
            }
        } catch let error as URLError {
            return .failed(Self.offlineCodes.contains(error.code) ? .offline : .server)
        } catch {
            return .failed(.server)
        }
    }

    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .dataNotAllowed,
    ]
}

// MARK: - 번역 상태

/// 번역할 원문 언어 판단(한 규칙). X가 붙인 언어 코드를 먼저 보고, 모르는 값이면 기기에서 판별한다.
enum XLanguage {
    /// 번역할 원문 언어(BCP-47). 번역하지 않을 글이면 nil: 한국어, 글자가 없는 글(zxx 미디어만·qme 미디어 링크·qht 해시태그만·
    /// qam 멘션만), 판별할 수 없는 글. und·qst(너무 짧음)·코드 없음은 NaturalLanguage로 판별해 한국어면 nil.
    static func source(of text: String?, hint: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let code = hint?.lowercased()
        if let code {
            if code == "ko" || code.hasPrefix("ko-") { return nil }
            if ["zxx", "qme", "qht", "qam"].contains(code) { return nil }
            if code != "und", code != "qst", let usable = XPostContent.language(code) { return usable }
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let lang = recognizer.dominantLanguage, lang != .undetermined, lang != .korean else { return nil }
        return lang.rawValue
    }
}

/// 번역할 토막들(본문·인용 글·각 아티클). key가 바뀌면 새로 번역한다.
struct XTranslationJob: Equatable {
    struct Part: Equatable {
        var id: String
        var text: String
    }

    var key: String
    /// 모든 토막의 언어가 같으면 그 언어, 여럿이면 nil(기기가 알아본다)
    var source: String?
    var parts: [Part]

    static let mainID = "main", quotedID = "quoted"
    static let articleTitleID = "articleTitle", articlePreviewID = "articlePreview"
    static let quotedArticleTitleID = "quotedArticleTitle", quotedArticlePreviewID = "quotedArticlePreview"

    func contains(_ id: String) -> Bool {
        parts.contains { $0.id == id }
    }

    /// 토막마다 언어를 따로 판단해 번역할 것만 넣는다(한국어 아티클·해시태그만 있는 글은 빠진다).
    static func make(_ post: XPostContent) -> XTranslationJob {
        var parts: [Part] = []
        var langs = Set<String>()
        func add(_ id: String, _ text: String?, hint: String?) {
            guard let text, let lang = XLanguage.source(of: text, hint: hint) else { return }
            parts.append(Part(id: id, text: text))
            langs.insert(lang.split(separator: "-").first.map(String.init) ?? lang)
        }
        add(mainID, post.text, hint: post.rawLang)
        if let q = post.quoted { add(quotedID, q.text, hint: q.rawLang) }
        if let a = post.article {
            add(articleTitleID, a.title, hint: nil)
            add(articlePreviewID, a.preview, hint: nil)
        }
        if let a = post.quoted?.article {
            add(quotedArticleTitleID, a.title, hint: nil)
            add(quotedArticlePreviewID, a.preview, hint: nil)
        }
        let source = langs.count == 1 ? langs.first : nil
        return XTranslationJob(key: post.id, source: source, parts: parts)
    }
}

enum XTranslationState: Equatable {
    /// 아직 시작 전(iOS 18+ 에서는 언어 자료를 확인하는 짧은 순간) 또는 이 iOS에서 화면 안 번역을 못 함(iOS 18 미만)
    case none
    case working
    case done([String: String])
    case failed
    /// 언어 자료를 아직 받지 않음: 사용자가 '번역 보기'를 눌러야 시작한다(누르면 시스템이 받기를 묻는다).
    /// 아이패드에서 첫 글이 자동으로 골라질 때 묻지도 않고 받기 창이 뜨지 않게.
    case needsDownload
    /// 기기 번역이 지원하지 않는 언어
    case unsupported
}

/// 앱 실행 동안 번역 결과를 기억한다(같은 글을 다시 열면 바로 보인다).
@MainActor
enum XTranslationCache {
    private static var store: [String: [String: String]] = [:]

    static func get(_ key: String) -> [String: String]? { store[key] }
    static func set(_ key: String, _ value: [String: String]) { store[key] = value }
}

// MARK: - 화면

struct XPostView: View {
    @EnvironmentObject private var model: AppModel
    let ref: XPostRef

    @State private var load: XPostLoad = .loading
    @State private var translation: XTranslationState = .none
    @State private var retryToken = 0
    /// 번역 시작·다시 번역 요청(늘 때마다 드라이버가 번역을 돌린다)
    @State private var translateRequest = 0

    init(ref: XPostRef) {
        self.ref = ref
        if let hit = XPostLoader.shared.cached(ref.id) {
            _load = State(initialValue: .loaded(hit))
            if let done = XTranslationCache.get(ref.id) {
                _translation = State(initialValue: .done(done))
            }
        }
    }

    /// 피드에 있는 같은 글(받기에 실패했을 때 한국어 한 줄 요약·반응 수를 빌린다)
    private var feedPost: XPost? {
        model.xSnapshot.feed?.items?.first { post in
            post.id == ref.id || Clean.text(post.url).flatMap(LinkRouting.xStatusID) == ref.id
        }
    }

    private var shareURL: URL? {
        if let raw = ref.url, let url = LinkRouting.webURL(raw) { return url }
        return URL(string: "https://x.com/i/status/\(ref.id)")
    }

    var body: some View {
        content
            // 개편 v3: 시스템 막대 대신 직접 만든 머리(원형 뒤로 · "X 글" · 원형 공유). 스크롤하면 아래 구분선이 나타난다.
            .pushedHeader(title: "X 글", pinnedTitle: true) {
                if let url = shareURL {
                    ShareLink(item: url) {
                        CircleToolLabel(systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PressScale(scale: 0.92, pressedTint: false))
                    .accessibilityLabel("공유")
                }
            }
            .zoomDestination(id: Route.xPost(ref).zoomID)
            .task(id: retryToken) {
                if case .loaded = load { return }
                load = .loading
                load = await XPostLoader.shared.load(ref.id)
            }
            .modifier(XTranslateDriver(job: job, request: translateRequest, state: $translation))
    }

    private var job: XTranslationJob? {
        guard case .loaded(let post) = load else { return nil }
        let job = XTranslationJob.make(post)
        return job.parts.isEmpty ? nil : job
    }

    @ViewBuilder
    private var content: some View {
        switch load {
        case .loading:
            ScrollView {
                ReadableColumn {
                    XPostSkeleton()
                }
            }
        case .loaded(let post):
            ScrollView {
                ReadableColumn {
                    XPostBody(post: post, feedPost: feedPost, job: job, translation: translation,
                              requestTranslation: { translateRequest += 1 })
                }
            }
        case .unavailable:
            fallback(notice: "지워졌거나 비공개로 바뀐 글이에요", retry: false)
        case .failed(let failure):
            fallback(notice: Self.failureText(failure), retry: true)
        }
    }

    /// 받지 못한 글: 피드 요약이 있으면 그것을 보이고, 없으면 빈 화면 한 문장 + 다시 받기.
    @ViewBuilder
    private func fallback(notice: String, retry: Bool) -> some View {
        let action = retry ? EmptyAction(title: "다시 받기", run: { retryToken += 1 }) : nil
        if let post = feedPost, let summary = XText.summary(post) {
            ScrollView {
                ReadableColumn {
                    XPostFallback(post: post, summary: summary, notice: notice, action: action)
                }
            }
        } else {
            EmptyState(symbol: .system("text.bubble"), title: notice, action: action)
        }
    }

    static func failureText(_ failure: LoadFailure) -> String {
        switch failure {
        case .offline: return "인터넷에 연결되지 않았어요"
        case .decode: return "글을 읽지 못했어요"
        case .notFound: return "지워졌거나 비공개로 바뀐 글이에요"
        case .server: return "글을 받지 못했어요"
        }
    }
}

// MARK: - 번역 드라이버

/// 번역을 iOS 버전에 맞게 건다. iOS 18+: 화면 안 번역(translationTask). 그 밖: 상태를 none으로 둔다
/// (iOS 17.4~17.x 시스템 번역 창 버튼은 XPostBody가 직접 단다).
private struct XTranslateDriver: ViewModifier {
    let job: XTranslationJob?
    let request: Int
    @Binding var state: XTranslationState

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.modifier(XInlineTranslation(job: job, request: request, state: $state))
        } else {
            content
        }
    }
}

/// iOS 18+ 화면 안 번역. 흐름: 글을 받으면 언어 자료를 확인한다(LanguageAvailability) →
///   받아 둠(installed): 바로 번역 / 받을 수 있음(supported): needsDownload(사용자가 '번역 보기'를 눌러야 시작, 누르면 시스템이
///   받기를 묻는다) / 지원 안 함: unsupported.
/// 화면이 사라져 작업이 취소되면(CancellationError) 상태를 바꾸지 않는다: 다시 보이면 translationTask가 같은 설정으로 다시 돈다.
@available(iOS 18.0, *)
private struct XInlineTranslation: ViewModifier {
    let job: XTranslationJob?
    let request: Int
    @Binding var state: XTranslationState
    @State private var config: TranslationSession.Configuration?

    private static let target = Locale.Language(identifier: "ko")

    func body(content: Content) -> some View {
        content
            .translationTask(config) { session in
                guard let job else { return }
                do {
                    let requests = job.parts.map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id) }
                    let responses = try await session.translations(from: requests)
                    var map: [String: String] = [:]
                    for r in responses {
                        if let id = r.clientIdentifier { map[id] = r.targetText }
                    }
                    let out = map
                    await MainActor.run {
                        XTranslationCache.set(job.key, out)
                        state = .done(out)
                    }
                } catch is CancellationError {
                    return
                } catch {
                    await MainActor.run { state = .failed }
                }
            }
            .task(id: job?.key) { await prepare() }
            .onChange(of: request) { _, _ in begin() }
    }

    /// 받은 글마다 한 번: 캐시 → 언어 자료 확인 → 바로 번역 또는 사용자 요청 대기
    private func prepare() async {
        guard let job else { return }
        if case .done = state { return }
        if let hit = XTranslationCache.get(job.key) {
            state = .done(hit)
            return
        }
        let availability = LanguageAvailability()
        let status: LanguageAvailability.Status
        if let source = job.source {
            status = await availability.status(from: Locale.Language(identifier: source), to: Self.target)
        } else if let first = job.parts.first {
            status = (try? await availability.status(for: first.text, to: Self.target)) ?? .supported
        } else {
            return
        }
        switch status {
        case .installed:
            begin()
        case .supported:
            state = .needsDownload
        case .unsupported:
            state = .unsupported
        @unknown default:
            state = .needsDownload
        }
    }

    /// 번역을 돌린다(처음이면 설정을 만들고, 이미 있으면 무효로 해 다시 돌린다).
    private func begin() {
        guard let job else { return }
        state = .working
        if config == nil {
            config = TranslationSession.Configuration(
                source: job.source.map { Locale.Language(identifier: $0) },
                target: Self.target
            )
        } else {
            config?.invalidate()
        }
    }
}

// MARK: - 본문

private struct XPostBody: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let post: XPostContent
    let feedPost: XPost?
    let job: XTranslationJob?
    let translation: XTranslationState
    /// 번역 시작(언어 자료를 받아야 할 때)·다시 번역
    let requestTranslation: () -> Void

    @State private var showsOriginal = false
    @State private var showsSystemTranslation = false

    private var translated: [String: String] {
        if case .done(let map) = translation { return map }
        return [:]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ① 작성자 줄
            XAuthorLine(author: post.author, createdAt: post.createdAt ?? feedPost?.createdAt, size: .large)
                .pushedHeaderTitle()
                .padding(.top, Space.l)
                .screenGutter()

            // ② 본문(번역이 주인공)
            mainText
                .padding(.top, Space.l)
                .screenGutter()

            // ③ 사진·영상
            if !post.photos.isEmpty || post.video != nil {
                XMediaView(photos: post.photos, video: post.video)
                    .padding(.top, Space.l)
                    .screenGutter()
            }

            // ④ 인용 글
            if let quoted = post.quoted {
                Button {
                    model.open(.xPost(XPostRef(id: quoted.id, url: Self.statusURL(quoted))), origin: .detail)
                } label: {
                    XQuotedCard(post: quoted, translated: translated[XTranslationJob.quotedID],
                                article: quoted.article, translatedTitle: translated[XTranslationJob.quotedArticleTitleID],
                                translatedPreview: translated[XTranslationJob.quotedArticlePreviewID])
                }
                .buttonStyle(PressScale(cornerRadius: Radius.card))
                .accessibilityHint("인용한 글을 열어요")
                .padding(.top, Space.l)
                .screenGutter()
            }

            // ⑤ 아티클(이 글 자체가 아티클일 때)
            if let article = post.article {
                XArticleCard(article: article, title: translated[XTranslationJob.articleTitleID],
                             preview: translated[XTranslationJob.articlePreviewID])
                    .padding(.top, Space.l)
                    .screenGutter()
            }

            // ⑥ 긴 글 안내
            if post.isTruncated {
                XNotice(symbol: "info.circle", text: "긴 글이라 앞부분만 받아졌어요")
                    .padding(.top, Space.m)
                    .screenGutter()
            }

            // ⑦ 글에 걸린 링크
            if !post.links.isEmpty {
                XLinkList(links: post.links)
                    .padding(.top, Space.xl)
                    .screenGutter()
            }

            // ⑧ 반응 수
            if let reactions = Self.reactions(post, feedPost) {
                Text(reactions)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .padding(.top, Space.xl)
                    .screenGutter()
            }
        }
        .padding(.bottom, 48)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: ② 본문

    /// 화면에 쓸 번역 상태. iOS 18+ 에서 none은 번역을 막 시작하려는 순간(받은 직후·다시 번역)이라 회색 줄로 보인다
    /// (원문과 '번역 보기'가 한 번 번쩍이지 않게).
    private var shownTranslation: XTranslationState {
        if #available(iOS 18.0, *), translation == .none { return .working }
        return translation
    }

    /// 본문을 번역하는지(한국어 글·해시태그만 있는 글·판별할 수 없는 글은 원문 그대로)
    private var translatesMain: Bool {
        job?.contains(XTranslationJob.mainID) ?? false
    }

    @ViewBuilder
    private var mainText: some View {
        if post.text.isEmpty {
            // 사진·영상만 있는 글
            EmptyView()
        } else if !translatesMain {
            bodyText(post.text)
        } else {
            switch shownTranslation {
            case .working:
                // 원문 길이에 맞춘 회색 줄(받은 뒤 높이가 크게 튀지 않게)
                SkeletonText(font: Typo.deck, lines: Self.estimatedLines(post.text),
                             widths: [.fraction(1), .fraction(0.94), .fraction(0.88), .fraction(0.6)], lineSpacing: 4)
                    .modifier(SkeletonPulse())
                    .accessibilityElement()
                    .accessibilityLabel("번역하는 중")
            case .done(let map):
                VStack(alignment: .leading, spacing: 0) {
                    bodyText(map[XTranslationJob.mainID] ?? post.text)
                    translatedCaption
                        .padding(.top, Space.m)
                    if showsOriginal {
                        originalText
                            .padding(.top, Space.m)
                            .transition(.opacity)
                    }
                }
            case .failed:
                VStack(alignment: .leading, spacing: 0) {
                    bodyText(post.text)
                    XInlineNotice(symbol: "exclamationmark.circle", warning: true, text: "번역하지 못했어요",
                                  actionTitle: "다시 번역", action: requestTranslation)
                        .padding(.top, Space.m)
                }
            case .needsDownload:
                // 언어 자료를 아직 받지 않음: 누르면 시스템이 받기를 묻고 번역한다(자동으로 묻지 않는다)
                VStack(alignment: .leading, spacing: 0) {
                    bodyText(post.text)
                    XInlineNotice(symbol: "character.bubble", warning: false, text: "처음 한 번은 번역할 언어를 받아요",
                                  actionTitle: "번역 보기", action: requestTranslation)
                        .padding(.top, Space.m)
                }
            case .unsupported:
                VStack(alignment: .leading, spacing: 0) {
                    bodyText(post.text)
                    XNotice(symbol: "info.circle", text: "기기 번역이 지원하지 않는 언어예요")
                        .padding(.top, Space.m)
                }
            case .none:
                // iOS 18 미만: 원문 + (17.4 이상이면) 시스템 번역 창 버튼
                VStack(alignment: .leading, spacing: 0) {
                    bodyText(post.text)
                    systemTranslateButton
                        .padding(.top, Space.m)
                }
            }
        }
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(Typo.deck)
            .foregroundStyle(Palette.ink)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "기기에서 번역했어요 · 원문 보기"
    private var translatedCaption: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Text("기기에서 번역했어요")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
            Text("·")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
                .accessibilityHidden(true)
            Button {
                withAnimation(reduceMotion ? nil : Motion.disclose) { showsOriginal.toggle() }
            } label: {
                HStack(spacing: 2) {
                    Text(showsOriginal ? "원문 접기" : "원문 보기")
                    Image(systemName: showsOriginal ? "chevron.up" : "chevron.down")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
                .font(Typo.fine.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .hitArea(vertical: 14, horizontal: 8)
            }
            .buttonStyle(.plain)
        }
    }

    private var originalText: some View {
        Text(post.text)
            .font(Typo.rowSub)
            .foregroundStyle(Palette.ink2)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.m)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .accessibilityLabel("원문, " + post.text)
    }

    @ViewBuilder
    private var systemTranslateButton: some View {
        if #available(iOS 17.4, *) {
            Button {
                showsSystemTranslation = true
            } label: {
                Label("번역 보기", systemImage: "character.bubble")
                    .font(Typo.rowSub.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .hitArea(vertical: 14)
            }
            .buttonStyle(.plain)
            .translationPresentation(isPresented: $showsSystemTranslation, text: post.text)
        }
    }

    // MARK: 계산

    /// 원문 글자 수로 번역문 줄 수를 어림한다(회색 줄 수). 2~10줄.
    static func estimatedLines(_ text: String) -> Int {
        min(max(text.count / 45 + 1, 2), 10)
    }

    /// "좋아요 1,234 · 리포스트 56 · 답글 12". 받은 값이 먼저, 리포스트는 피드 값만 있다.
    static func reactions(_ post: XPostContent, _ feed: XPost?) -> String? {
        var parts: [String] = []
        if let likes = post.likes ?? feed?.likes { parts.append("좋아요 " + NumberText.grouped(likes)) }
        if let reposts = feed?.reposts { parts.append("리포스트 " + NumberText.grouped(reposts)) }
        if let replies = post.replies, replies > 0 { parts.append("답글 " + NumberText.grouped(replies)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func statusURL(_ post: XPostContent) -> String {
        if let handle = post.author.handle { return "https://x.com/\(handle)/status/\(post.id)" }
        return "https://x.com/i/status/\(post.id)"
    }
}

// MARK: - 작성자 줄

private struct XAuthorLine: View {
    enum Size { case large, small }

    let author: XPostContent.Author
    let createdAt: String?
    let size: Size
    @ScaledMetric(relativeTo: .headline) private var largeAvatar: CGFloat = 44
    @ScaledMetric(relativeTo: .footnote) private var smallAvatar: CGFloat = 22

    private var avatarSize: CGFloat { size == .large ? largeAvatar : smallAvatar }

    private var name: String {
        author.name ?? author.handle.map { "@" + $0 } ?? "X 사용자"
    }

    private var detail: String {
        var parts: [String] = []
        if let handle = author.handle, author.name != nil { parts.append("@" + handle) }
        let time = TimeText.relative(createdAt)
        if !time.isEmpty { parts.append(time) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: size == .large ? Space.m : Space.s) {
            avatar
            if size == .large {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(Typo.rowMain)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(Typo.meta)
                            .foregroundStyle(Palette.ink2)
                            .lineLimit(1)
                    }
                }
            } else {
                HStack(spacing: Space.xs) {
                    Text(name)
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(Typo.eyebrow)
                            .foregroundStyle(Palette.ink2)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var avatar: some View {
        XRemoteImage(url: author.avatar, background: Palette.surface)
        .frame(width: avatarSize, height: avatarSize)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

// MARK: - 사진·영상

/// 바깥 사진 한 장(채워 자름). 받는 중은 바탕색, 받지 못하면 바탕색 + 사진 기호(빈 칸으로 남지 않게).
private struct XRemoteImage: View {
    let url: URL?
    let background: Color

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else if phase.error != nil {
                ZStack {
                    background
                    Image(systemName: "photo")
                        .foregroundStyle(Palette.ink3)
                }
            } else {
                background
            }
        }
    }
}

private struct XMediaView: View {
    let photos: [XPostContent.Photo]
    let video: XPostContent.Video?
    @State private var viewer: XPhotoViewerItem?

    var body: some View {
        VStack(spacing: Space.s) {
            if let video {
                XVideoPlayer(video: video)
            }
            if photos.count == 1, let photo = photos.first {
                photoCell(photo, index: 0, aspect: Self.aspect(photo))
            } else if photos.count > 1 {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.s), GridItem(.flexible(), spacing: Space.s)],
                          spacing: Space.s) {
                    ForEach(Array(photos.enumerated()), id: \.offset) { i, photo in
                        photoCell(photo, index: i, aspect: 1)
                    }
                }
            }
        }
        .fullScreenCover(item: $viewer) { item in
            XPhotoViewer(photos: photos, start: item.index)
        }
    }

    /// 사진 칸. 크기를 먼저 잡아(비율 고정) 받은 뒤 화면이 튀지 않게 한다. 세로로 긴 사진은 4:5까지만.
    private func photoCell(_ photo: XPostContent.Photo, index: Int, aspect: CGFloat) -> some View {
        Button {
            viewer = XPhotoViewerItem(index: index)
        } label: {
            Color.clear
                .aspectRatio(aspect, contentMode: .fit)
                .overlay {
                    XRemoteImage(url: photo.url, background: Palette.surface)
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        }
        .buttonStyle(PressScale(scale: 0.98, cornerRadius: Radius.tile))
        .accessibilityLabel(Self.photoLabel(photo, index: index, count: photos.count))
        .accessibilityHint("크게 봐요")
    }

    /// "사진 3장 중 1번째, (대체 글)". 글쓴이가 단 대체 글이 있으면 덧붙인다.
    static func photoLabel(_ photo: XPostContent.Photo, index: Int, count: Int) -> String {
        let base = count > 1 ? "사진 \(count)장 중 \(index + 1)번째" : "사진"
        guard let alt = photo.alt else { return base }
        return base + ", " + alt
    }

    static func aspect(_ photo: XPostContent.Photo) -> CGFloat {
        guard let w = photo.width, let h = photo.height, w > 0, h > 0 else { return 16.0 / 9.0 }
        return max(CGFloat(w) / CGFloat(h), 0.8)
    }
}

private struct XPhotoViewerItem: Identifiable {
    let index: Int
    var id: Int { index }
}

/// 사진 크게 보기(검은 바탕, 좌우로 넘김, 닫기)
private struct XPhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [XPostContent.Photo]
    @State private var page: Int

    init(photos: [XPostContent.Photo], start: Int) {
        self.photos = photos
        _page = State(initialValue: start)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $page) {
                ForEach(Array(photos.enumerated()), id: \.offset) { i, photo in
                    AsyncImage(url: photo.url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFit()
                        } else if phase.error != nil {
                            Text("사진을 불러오지 못했어요")
                                .font(Typo.rowSub)
                                .foregroundStyle(.white)
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                    .tag(i)
                    .accessibilityLabel(photos.count > 1 ? "사진 \(photos.count)장 중 \(i + 1)번째" : "사진")
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
            .ignoresSafeArea()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.5), in: Circle())
            }
            .accessibilityLabel("닫기")
            .padding(Space.l)
        }
    }
}

/// 영상: 처음에는 대표 사진 + 재생 기호, 누르면 그 자리에서 재생한다(움직이는 그림(GIF)은 소리 없이 되풀이).
private struct XVideoPlayer: View {
    let video: XPostContent.Video
    @State private var player: AVPlayer?
    @State private var loopObserver: NSObjectProtocol?

    var body: some View {
        Color.clear
            .aspectRatio(CGFloat(max(video.aspect ?? 16.0 / 9.0, 0.8)), contentMode: .fit)
            .overlay {
                if let player {
                    VideoPlayer(player: player)
                } else {
                    Button(action: start) {
                        ZStack {
                            XRemoteImage(url: video.poster, background: Palette.surface)
                            Image(systemName: "play.fill")
                                .font(.title2)
                                .foregroundStyle(.white)
                                .frame(width: 56, height: 56)
                                .background(.black.opacity(0.55), in: Circle())
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScale(scale: 0.98, pressedTint: false))
                    .accessibilityLabel(video.isGIF ? "움직이는 그림 재생" : "영상 재생")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .onDisappear {
                // 다른 화면으로 갔다 돌아오면 대표 사진부터 다시(움직이는 그림의 반복 관찰자도 함께 지운다)
                player?.pause()
                player = nil
                if let loopObserver { NotificationCenter.default.removeObserver(loopObserver) }
                loopObserver = nil
            }
    }

    private func start() {
        let p = AVPlayer(url: video.stream)
        if !video.isGIF {
            // 소리 있는 영상: 아이폰 무음 스위치가 켜져 있어도 소리가 나게(사용자가 직접 재생을 눌렀을 때만)
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        }
        if video.isGIF {
            p.isMuted = true
            loopObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: p.currentItem, queue: .main
            ) { _ in
                p.seek(to: .zero)
                p.play()
            }
        }
        player = p
        p.play()
    }
}

// MARK: - 인용 글·아티클

private struct XQuotedCard: View {
    let post: XPostContent
    let translated: String?
    let article: XPostContent.Article?
    let translatedTitle: String?
    let translatedPreview: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            XAuthorLine(author: post.author, createdAt: post.createdAt, size: .small)
            if !post.text.isEmpty {
                Text(translated ?? post.text)
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink)
                    .lineSpacing(3)
                    .lineLimit(6)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let photo = post.photos.first {
                Color.clear
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .overlay {
                        XRemoteImage(url: photo.url, background: Palette.canvas)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                    .accessibilityHidden(true)
            }
            if let article {
                XArticleText(article: article, title: translatedTitle, preview: translatedPreview)
            }
            HStack(spacing: 2) {
                Text("인용한 글 보기")
                Image(systemName: "chevron.right")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .font(Typo.fine.weight(.semibold))
            .foregroundStyle(Palette.accent)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// 아티클 제목·앞부분(번역이 있으면 번역). 본문 전체는 로그인 없이 받을 수 없어 안내를 붙인다.
private struct XArticleText: View {
    let article: XPostContent.Article
    let title: String?
    let preview: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("X 아티클")
                .font(Typo.eyebrowStrong)
                .foregroundStyle(Palette.ink2)
            if let t = title ?? article.title {
                Text(t)
                    .font(Typo.rowMain)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let p = preview ?? article.preview {
                Text(p)
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink2)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("아티클은 앞부분만 볼 수 있어요")
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct XArticleCard: View {
    let article: XPostContent.Article
    let title: String?
    let preview: String?

    var body: some View {
        XArticleText(article: article, title: title, preview: preview)
            .padding(Space.l)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

// MARK: - 링크·안내

/// 글에 걸린 바깥 링크. 누르면 앱 안 사파리(X 글 주소면 이 화면을 하나 더).
private struct XLinkList: View {
    @EnvironmentObject private var model: AppModel
    let links: [XPostContent.Link]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("글에 걸린 링크")
                .font(Typo.eyebrowStrong)
                .foregroundStyle(Palette.ink2)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Space.xs)
            ForEach(Array(links.enumerated()), id: \.offset) { i, link in
                if i > 0 { Hairline() }
                Button {
                    model.openURL(link.url, origin: .detail)
                } label: {
                    HStack(spacing: Space.m) {
                        Image(systemName: LinkRouting.xStatusID(link.url) != nil ? "text.bubble" : "link")
                            .foregroundStyle(Palette.ink3)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text(link.display)
                            .font(Typo.rowSub)
                            .foregroundStyle(Palette.accent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .imageScale(.small)
                            .foregroundStyle(Palette.ink3)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
                .accessibilityAddTraits(.isLink)
            }
        }
    }
}

/// 한 줄 안내 + 버튼 하나(번역 실패·언어 받기·글 받기 실패). 가장 큰 글자(AX)에서는 글과 버튼을 세로로 쌓는다.
private struct XInlineNotice: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let symbol: String
    let warning: Bool
    let text: String
    let actionTitle: String?
    let action: (() -> Void)?

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.s))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Image(systemName: symbol)
                    .foregroundStyle(warning ? Palette.warning : Palette.ink3)
                    .accessibilityHidden(true)
                Text(text)
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(Typo.rowSub.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .hitArea(vertical: 14)
                }
                .buttonStyle(.plain)
            }
        }
        .font(Typo.rowSub)
    }
}

private struct XNotice: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Typo.rowSub)
        .foregroundStyle(Palette.ink2)
    }
}

// MARK: - 받는 중·받지 못함

/// 받는 중: 작성자 줄 + 본문 네 줄 + 사진 자리 모양의 회색 자리
private struct XPostSkeleton: View {
    @ScaledMetric(relativeTo: .headline) private var avatar: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.m) {
                SkeletonBlock(width: avatar, height: avatar, radius: avatar / 2)
                VStack(alignment: .leading, spacing: 2) {
                    SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(0.4)])
                    SkeletonText(font: Typo.meta, lines: 1, widths: [.fraction(0.55)])
                }
            }
            .padding(.top, Space.l)
            SkeletonText(font: Typo.deck, lines: 4,
                         widths: [.fraction(1), .fraction(0.94), .fraction(0.88), .fraction(0.5)], lineSpacing: 4)
                .padding(.top, Space.l)
        }
        .screenGutter()
        .modifier(SkeletonPulse())
        .accessibilityElement()
        .accessibilityLabel("글을 받는 중")
    }
}

/// 받지 못한 글: 피드의 작성자·한국어 한 줄 요약 + 이유 한 문장(+ 다시 받기)
private struct XPostFallback: View {
    let post: XPost
    let summary: String
    let notice: String
    let action: EmptyAction?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            XAuthorLine(author: XPostContent.Author(name: Clean.text(post.authorName),
                                                    handle: Clean.text(post.handle).map {
                                                        $0.hasPrefix("@") ? String($0.dropFirst()) : $0
                                                    },
                                                    avatar: nil),
                        createdAt: post.createdAt, size: .large)
                .padding(.top, Space.l)
            Text(summary)
                .font(Typo.deck)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Space.l)
            XInlineNotice(symbol: "exclamationmark.circle", warning: true, text: notice + ". 한국어 요약만 보여요",
                          actionTitle: action?.title, action: action?.run)
                .padding(.top, Space.m)
        }
        .padding(.bottom, 48)
        .screenGutter()
    }
}
