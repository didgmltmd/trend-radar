import SwiftUI
import UIKit

// 기술 카드(명세 D-3). 피드 항목·지난 설명·브리핑 항목·릴리스·저장본·찾는 중·못 찾음을 한 화면에서 그린다.
// 밀어 넣어 연다(아이패드는 오른쪽 칸). 원문으로 가는 길은 아래 띠의 주 버튼 하나뿐이다.
// 복사(UIPasteboard)와 공유는 앱 쪽(이 파일)에서만 한다.

// MARK: - DetailView

struct DetailView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.horizontalSizeClass) private var sizeClass
    private let route: Route
    /// 저장본 카드에서 저장을 취소해도 카드가 사라지지 않게 마지막으로 본 저장본을 쥐고 있는다.
    @State private var retainedEntry: SavedEntry?
    /// 위·아래 넘기기로 도착한 카드는 투명도 0에서 시작해 Motion.swap(0.2초)으로 나타난다(D-3, C-6 swap).
    @State private var swapOpacity: Double

    init(route: Route) {
        self.route = route
        _swapOpacity = State(initialValue: DetailSwap.pending == route ? 0 : 1)
    }

    var body: some View {
        let phase = currentPhase
        let paging = pagingInfo(phase)
        phaseView(phase, titleLabel: paging?.shownLabel)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(sizeClass == .compact ? .hidden : .automatic, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if let paging, paging.count > 1 {
                        Text(paging.title)
                            .font(Typo.meta)
                            .foregroundStyle(Palette.ink2)
                            .lineLimit(1)
                            .accessibilityLabel(paging.spokenTitle)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let paging, paging.count > 1 {
                        Button {
                            go(paging.previous)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .disabled(paging.previous == nil)
                        .keyboardShortcut(.upArrow, modifiers: [])
                        .accessibilityLabel("이전 기술")
                        Button {
                            go(paging.next)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .disabled(paging.next == nil)
                        .keyboardShortcut(.downArrow, modifiers: [])
                        .accessibilityLabel("다음 기술")
                    }
                    if let url = shareURL(phase) {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("공유")
                    }
                }
            }
            .onAppear {
                retainSavedEntry()
                revealIfSwapped()
            }
            .onChange(of: route) { _, newRoute in
                // 같은 화면이 그대로 남아 경로만 바뀐 경우: 적어 둔 도착 표시가 남지 않게 지운다.
                if DetailSwap.pending == newRoute { DetailSwap.pending = nil }
            }
            .task(id: route) {
                // 찾는 중이거나 지난 설명으로 먼저 보여 준 것은 이번 실행의 받기가 끝나면 다시 찾는다(B-3 4단계).
                guard needsRefreshWait else { return }
                await model.awaitRefresh()
            }
    }

    // MARK: 상태

    private enum Phase {
        case card(CardModel, itemID: String?)
        case searching
        case notFound
    }

    private var currentPhase: Phase {
        let snapshot = model.snapshot
        switch route {
        case .item(let ref):
            switch model.resolve(ref) {
            case .found(let content):
                return .card(CardModel.make(content, snapshot: snapshot, now: Date()), itemID: Self.itemID(content))
            case .searching:
                return .searching
            case .missing:
                if let card = CardModel.missing(ref) {
                    return .card(card, itemID: ref.id)
                }
                return .notFound
            }
        case .briefingItem(let ref):
            if let content = model.content(ref) {
                return .card(CardModel.make(content, snapshot: snapshot, now: Date()), itemID: nil)
            }
            // 앱이 가진 브리핑에 그 항목이 아직 없으면(캐시 없음·옛 브리핑으로 온 딥링크 pick) 받기가 끝날 때까지 회색 자리
            if model.loading || !model.refreshedThisLaunch || model.refreshTask != nil {
                return .searching
            }
            return .notFound
        case .saved(let ref):
            if let entry = savedEntry(ref.id) {
                return .card(CardModel.make(.saved(entry), snapshot: snapshot, now: Date()), itemID: entry.id)
            }
            return .notFound
        case .topic, .referenceList, .xPost:
            return .notFound
        }
    }

    private static func itemID(_ content: DetailContent) -> String? {
        switch content {
        case .feed(let item, _): return item.id
        case .past(let ex): return ex.id
        case .briefing: return nil
        case .saved(let entry): return entry.id
        }
    }

    private var needsRefreshWait: Bool {
        guard !model.refreshedThisLaunch else { return false }
        switch route {
        case .item(let ref):
            switch model.resolve(ref) {
            case .searching: return true
            case .found(.past): return true
            default: return false
            }
        case .briefingItem(let ref):
            return model.content(ref) == nil
        default:
            return false
        }
    }

    /// 저장함에 있으면 그것, 이 카드에서 방금 저장을 취소했으면 쥐고 있던 것
    private func savedEntry(_ id: String) -> SavedEntry? {
        if let entry = bookmarks.entry(id: id) { return entry }
        guard let retained = retainedEntry, retained.id == id else { return nil }
        return retained
    }

    private func retainSavedEntry() {
        guard case .saved(let ref) = route, let entry = bookmarks.entry(id: ref.id) else { return }
        retainedEntry = entry
    }

    private func shareURL(_ phase: Phase) -> URL? {
        guard case .card(let card, _) = phase else { return nil }
        return card.shareURL
    }

    // MARK: 위·아래 넘기기

    private struct Paging {
        var label: String
        var position: Int       // 0부터
        var count: Int
        var previous: Route?
        var next: Route?

        /// "지금 뜨는 · 3/12"
        var title: String {
            let place = "\(position + 1)/\(count)"
            return label.isEmpty ? place : label + " · " + place
        }

        /// VoiceOver: "써 볼 것, 5개 중 1번째". 범위 이름은 카드 출처 줄에서 빠질 수 있으므로 여기서 읽는다.
        var spokenTitle: String {
            let place = "\(count)개 중 \(position + 1)번째"
            return label.isEmpty ? place : label + ", " + place
        }

        /// 제목 막대에 보이는 범위 이름(넘길 것이 2개 이상일 때만 보인다). 비었으면 nil.
        var shownLabel: String? {
            count > 1 && !label.isEmpty ? label : nil
        }
    }

    private func pagingInfo(_ phase: Phase) -> Paging? {
        guard case .card(_, let itemID) = phase else { return nil }
        switch route {
        case .item(let ref):
            guard let scope = ref.scope, let id = itemID ?? ref.id,
                  let position = scope.ids.firstIndex(of: id) else { return nil }
            let previous: Route? = position > 0 ? itemRoute(scope.ids[position - 1], scope: scope) : nil
            let next: Route? = position + 1 < scope.ids.count ? itemRoute(scope.ids[position + 1], scope: scope) : nil
            return Paging(label: scope.label, position: position, count: scope.ids.count,
                          previous: previous, next: next)
        case .saved(let ref):
            guard let scope = ref.scope, let position = scope.ids.firstIndex(of: ref.id) else { return nil }
            let previous: Route? = position > 0
                ? Route.saved(SavedRef(id: scope.ids[position - 1], scope: scope)) : nil
            let next: Route? = position + 1 < scope.ids.count
                ? Route.saved(SavedRef(id: scope.ids[position + 1], scope: scope)) : nil
            return Paging(label: scope.label, position: position, count: scope.ids.count,
                          previous: previous, next: next)
        case .briefingItem(let ref):
            let count = sectionCount(ref.section)
            guard ref.index >= 0, ref.index < count else { return nil }
            let previous: Route? = ref.index > 0
                ? Route.briefingItem(BriefingRef(section: ref.section, index: ref.index - 1)) : nil
            let next: Route? = ref.index + 1 < count
                ? Route.briefingItem(BriefingRef(section: ref.section, index: ref.index + 1)) : nil
            return Paging(label: ref.section.title, position: ref.index, count: count,
                          previous: previous, next: next)
        case .topic, .referenceList, .xPost:
            return nil
        }
    }

    private func itemRoute(_ id: String, scope: PagingScope) -> Route {
        if let item = model.snapshot.findItem(id: id, url: nil) {
            return .item(ItemRef(item: item, ex: model.snapshot.explanation(item), scope: scope))
        }
        return .item(ItemRef(id: id, scope: scope))
    }

    private func sectionCount(_ section: BriefingSection) -> Int {
        guard let briefing = model.snapshot.briefing else { return 0 }
        switch section {
        case .tryNow: return briefing.tryNow.count
        case .watch: return briefing.watch.count
        case .reference: return briefing.reference.count
        }
    }

    /// 같은 화면에서 내용만 바꾼다(밀어 넣는 움직임 없이). 아이패드는 선택도 옮겨 왼쪽 고른 줄이 따라간다.
    /// 도착할 경로를 적어 두면 새로 그려지는 카드가 투명도 0.2초로 나타나고, 새 화면이라 맨 위부터 보인다.
    private func go(_ target: Route?) {
        guard let target else { return }
        DetailSwap.pending = target
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            model.replaceCurrent(with: target)
        }
    }

    private func revealIfSwapped() {
        guard swapOpacity < 1 else { return }
        if DetailSwap.pending == route { DetailSwap.pending = nil }
        withAnimation(Motion.swap) {
            swapOpacity = 1
        }
    }

    // MARK: 그리기

    /// titleLabel: 제목 막대에 보이는 넘기기 범위 이름("써 볼 것"). 카드 출처 줄이 같은 이름을 되풀이하지 않게 넘긴다.
    @ViewBuilder
    private func phaseView(_ phase: Phase, titleLabel: String?) -> some View {
        switch phase {
        case .card(let card, _):
            ScrollView {
                ReadableColumn {
                    DetailCardBody(card: card, titleLabel: titleLabel)
                }
                .opacity(swapOpacity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if card.saveEntry != nil || card.primary != nil {
                    ActionBar(entry: card.saveEntry, primary: card.primary)
                }
            }
        case .searching:
            ScrollView {
                ReadableColumn {
                    SkeletonRows(.card)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ActionBar(entry: nil, primary: nil, enabled: false)
            }
        case .notFound:
            EmptyState(title: "이 소식을 찾지 못했어요",
                       action: EmptyAction(title: "소식 보기", run: {
                           model.goToNews(.hot, filter: .all)
                       }))
        }
    }
}

/// 위·아래 넘기기로 바꿀 때 도착할 경로(DetailView.go가 적고, 새로 그려진 카드가 나타나며 지운다).
private enum DetailSwap {
    static var pending: Route?
}

// MARK: - 카드 본문 (D-3 ①~⑭)

private struct DetailCardBody: View {
    let card: CardModel
    /// 제목 막대에 보이는 넘기기 범위 이름(없으면 nil). 브리핑 구간 이름과 같으면 ① 출처 줄에서 뺀다.
    let titleLabel: String?
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let sourceLine = card.sourceLine(titleLabel: titleLabel)
        VStack(alignment: .leading, spacing: 0) {
            // ① 출처 줄
            if !sourceLine.isEmpty {
                HStack(spacing: 6) {
                    mark
                    Text(sourceLine)
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(2)
                }
                .padding(.top, Space.s)
                .screenGutter()
            }

            // ② 이름
            Text(card.name)
                .font(Typo.cardTitle)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Space.s)
                .screenGutter()
                .accessibilityAddTraits(.isHeader)

            // ③ 원문 제목
            if let original = card.originalTitle {
                Text(original)
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.xs)
                    .screenGutter()
            }

            // ④ 한 줄 설명 / 안내 / 받기 실패
            if card.explainFailed {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(Palette.warning)
                        .accessibilityHidden(true)
                    Text("설명을 받지 못했어요")
                        .foregroundStyle(Palette.ink2)
                    Button {
                        Task { await model.refresh(force: true) }
                    } label: {
                        // 글자 높이는 그대로 두고 누르는 영역만 44로(C-3)
                        Text("다시 받기")
                            .font(Typo.rowSub.weight(.semibold))
                            .foregroundStyle(Palette.accent)
                            .hitArea(vertical: 14)
                    }
                    .buttonStyle(.plain)
                }
                .font(Typo.rowSub)
                .padding(.top, Space.m)
                .screenGutter()
            } else if card.noExplanation, let notice = card.notice {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Image(systemName: "info.circle")
                        .accessibilityHidden(true)
                    Text(notice)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(Typo.rowSub)
                .foregroundStyle(Palette.ink2)
                .padding(.top, Space.m)
                .screenGutter()
            } else if let deck = card.deck {
                Text(deck)
                    .font(Typo.deck)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.m)
                    .screenGutter()
            }

            // ⑤ 기술 설명 연결(브리핑 항목)
            if let link = card.techLink {
                CrossLinkRow(title: card.techLinkTitle) {
                    model.open(.item(link), origin: .detail)
                }
                .padding(.top, Space.m)
                .screenGutter()
            }

            // ⑥ 지표 칸
            if !card.stats.isEmpty {
                StatGrid(cells: card.stats, caption: card.statsCaption)
                    .padding(.top, 20)
                    .screenGutter()
            }

            // ⑦ 브리핑 연결(피드 항목)
            if let mention = card.briefingMention, let title = card.briefingMentionTitle {
                CrossLinkRow(title: title) {
                    model.goToBriefing(.briefingRow(BriefingRef(section: mention.section, index: mention.index)))
                }
                .padding(.top, Space.m)
                .screenGutter()
            }

            // ⑧ 주제 칩(좌우 여백은 가로 스크롤 안에서 넣음)
            if !card.topics.isEmpty {
                TopicChips(card.topics)
                    .padding(.top, Space.l)
            }

            // ⑨ 구분선 → ⑩ 질문 칸(⑫ 토론은 반응 칸 바로 아래) · ⑬ 관련 링크 · ⑭ 근거
            if card.hasLowerBlocks {
                Hairline()
                    .padding(.vertical, Space.xl)
                    .screenGutter()
                VStack(alignment: .leading, spacing: Space.xl) {
                    if !card.sections.isEmpty {
                        VStack(alignment: .leading, spacing: 28) {
                            ForEach(card.sections) { section in
                                VStack(alignment: .leading, spacing: Space.m) {
                                    QASection(title: section.title, stamp: section.stamp, body: section.body)
                                    if section.id == discussionAnchor, let discussion = card.discussion {
                                        DiscussionRow(discussion)
                                    }
                                }
                            }
                        }
                    }
                    // 반응 칸이 없으면 토론 줄은 질문 칸들 뒤 제자리
                    if discussionAnchor == nil, let discussion = card.discussion {
                        DiscussionRow(discussion)
                    }
                    if !card.related.isEmpty {
                        LinkChips(card.related)
                    }
                    if let basis = card.basis {
                        BasisLine(basis)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .screenGutter()
            }
        }
        .padding(.bottom, Space.l)
    }

    /// 토론 줄을 붙일 반응 칸 id(없으면 nil)
    private var discussionAnchor: String? {
        card.discussionAnchor
    }

    /// 출처 타일(브리핑 항목은 브리핑 표시). 줄 안에서는 이름 글자가 있어 VoiceOver에서 숨긴다.
    @ViewBuilder
    private var mark: some View {
        if card.isBriefing {
            DetailBriefingMark(size: 20)
                .accessibilityHidden(true)
        } else if !card.source.isEmpty {
            SourceMark(source: card.source, size: 20)
                .accessibilityHidden(true)
        }
    }
}

/// 브리핑 항목의 표시: SourceMark와 같은 옅은 면 타일(accent)에 sunrise.
private struct DetailBriefingMark: View {
    private let size: CGFloat
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    @Environment(\.colorScheme) private var colorScheme

    init(size: CGFloat) {
        self.size = size
    }

    var body: some View {
        let side = size * scale
        Image(systemName: "sunrise")
            .resizable()
            .scaledToFit()
            .frame(width: side * 0.55, height: side * 0.55)
            .foregroundStyle(Palette.accent)
            .frame(width: side, height: side)
            .background(Palette.accent.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
    }
}

// MARK: - ⑥ 지표 칸

/// 칸 1~3개를 같은 폭으로. 값 stat(늘어난 값 accent), 설명 fine ink2. AX 크기에서는 세로로 쌓는다.
struct StatGrid: View {
    private let cells: [StatCell]
    private let caption: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var minHeight: CGFloat = 64

    init(cells: [StatCell], caption: String?) {
        self.cells = cells
        self.caption = caption
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s) {
                    cellViews
                }
            } else {
                HStack(alignment: .top, spacing: Space.s) {
                    cellViews
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let caption {
                Text(caption)
                    .font(Typo.fine)
                    .foregroundStyle(Palette.ink3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cellViews: some View {
        ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
            VStack(alignment: .leading, spacing: 2) {
                Text(cell.value)
                    .font(Typo.stat)
                    .foregroundStyle(cell.emphasized ? Palette.accent : Palette.ink)
                    .lineLimit(2)
                    .contentTransition(.numericText())
                if !cell.caption.isEmpty {
                    Text(cell.caption)
                        .font(Typo.fine)
                        .foregroundStyle(Palette.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Space.m)
            .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - ⑩ 질문 칸

/// 칸 제목(rowMain 17 semibold ink, 오른쪽에 stamp fine ink3) → 8 → 본문. 제목이 없으면 본문만.
/// 본문(가독성 명세 3-4): 1문장 = 한 문단, 2문장 이상 = 문장마다 단락(점 없음, 사이 12),
/// 어디에 쓰나요 = 점 목록. 모두 body ink2, 줄 간격 4, 고를 수 있음. 칸 사이 28은 화면이 둔다.
/// 해 보기(명령 칸·문장 칸)는 TryItSection이 그린다: 제목 줄 오른쪽에 [보내기][복사], 상자에는 글만.
struct QASection: View {
    private let title: String?
    private let stamp: String?
    private let content: CardSection.Body
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String?, stamp: String? = nil, body: CardSection.Body) {
        self.title = title
        self.stamp = stamp
        self.content = body
    }

    var body: some View {
        switch content {
        case .code(let code):
            TryItSection(title: title, copyText: code, sharesText: true) {
                CodeBlock(code)
            }
        case .prose(let text, let commands):
            // 백틱 명령이 있으면 복사·보내기는 명령만(줄마다), 없으면 [복사]가 문장 전체
            if commands.isEmpty {
                TryItSection(title: title, copyText: text, sharesText: false) {
                    ProseBlock(text, commands: commands)
                }
            } else {
                TryItSection(title: title, copyText: commands.joined(separator: "\n"), sharesText: true,
                             commandsOnly: true) {
                    ProseBlock(text, commands: commands)
                }
            }
        case .text, .sentences, .list:
            VStack(alignment: .leading, spacing: Space.s) {
                if let title {
                    titleRow(title)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                }
                contentView
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 제목 | stamp(오른쪽 끝, 제목 기준선). 큰 글씨(AX)에서는 둘이 한 줄에서 서로 밀리지 않게 stamp를 제목 아래로 내린다.
    @ViewBuilder
    private func titleRow(_ title: String) -> some View {
        let titleText = Text(title)
            .font(Typo.rowMain)
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
        if let stamp {
            let stampText = Text(stamp)
                .font(Typo.fine)
                .foregroundStyle(Palette.ink3)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    titleText
                    stampText
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    titleText
                    Spacer(minLength: Space.s)
                    stampText
                        .lineLimit(1)
                }
            }
        } else {
            titleText
        }
    }

    /// 글 칸 본문(해 보기 칸은 body에서 TryItSection으로 갈라 여기 오지 않는다)
    @ViewBuilder
    private var contentView: some View {
        switch content {
        case .text(let text):
            SentenceStack([text], selectable: true)
        case .sentences(let sentences):
            SentenceStack(sentences, style: .paragraphs, selectable: true)
        case .list(let items):
            SentenceStack(items, style: .bullets, selectable: true)
        case .code, .prose:
            EmptyView()
        }
    }
}

// MARK: - ⑪ 해 보기 칸

/// 명령 칸의 글: 가로 스크롤(원문 줄 유지). 상자·[보내기][복사]는 TryItSection이 둘러싼다.
struct CodeBlock: View {
    private let code: String

    init(_ code: String) {
        self.code = code
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(code)
                .font(Typo.code)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: true, vertical: true)
                .textSelection(.enabled)
        }
    }
}

/// 한글 문장인 해 보기의 글: 원문 문장을 그대로 보인다(가독성 명세 3-4). 상자·[보내기][복사]는 TryItSection이 둘러싼다.
/// 문장 글자는 다른 칸 본문과 같은 body ink2다. 백틱 명령(commands)이 있으면 그 토막만 코드 글꼴 + ink + hairline 바탕
/// (백틱 글자는 안 보임)이라, 복사·보내기가 다룰 명령이 문장 사이에서 한눈에 보인다. 명령을 두 번 보이지 않는다.
struct ProseBlock: View {
    private let text: String
    private let commands: [String]

    init(_ text: String, commands: [String] = []) {
        self.text = text
        self.commands = commands
    }

    var body: some View {
        Text(TryItText.attributed(text, text: Palette.ink2, code: Palette.ink))
            .font(Typo.body)
            .lineSpacing(4)
            .foregroundStyle(Palette.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 해 보기 칸 한 벌: 제목 줄("해 보기" rowMain ink | 오른쪽 끝 [보내기] [복사], 제목 기준선) → 8 → 글 상자.
/// 상자 = surface + hairline 테두리, 모서리 12, 안쪽 12. 상자 안에는 글만 둔다(버튼이 상자 첫 줄을 차지하지 않게).
/// [복사] → 1.5초 "복사했어요" + 촉감 + VoiceOver 알림. '복사' → '복사했어요'로 바뀌어도 옆 [보내기]가 밀리지 않게 폭을 잡아 둔다.
/// commandsOnly면 복사·보내기가 상자 안 문장이 아니라 명령만 다룬다(VoiceOver "명령 복사"·"명령 보내기").
/// 큰 글씨(AX)에서는 제목과 버튼이 한 줄에서 서로 밀리지 않게 버튼을 제목 아래 줄로 내린다(QASection.titleRow와 같은 규칙).
/// 제목이 없으면 버튼만 오른쪽 끝에 둔다.
private struct TryItSection<Content: View>: View {
    private let title: String?
    private let copyText: String
    private let sharesText: Bool
    private let commandsOnly: Bool
    private let content: Content
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var copied = false
    @State private var copyCount = 0

    init(title: String?, copyText: String, sharesText: Bool, commandsOnly: Bool = false,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.copyText = copyText
        self.sharesText = sharesText
        self.commandsOnly = commandsOnly
        self.content = content()
    }

    /// VoiceOver 버튼 이름. 복사한 뒤 1.5초는 화면 글과 같은 "복사했어요".
    private var copyLabel: String {
        if copied { return "복사했어요" }
        return commandsOnly ? "명령 복사" : "복사"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            header
            content
                .padding(Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                        .strokeBorder(Palette.hairline, lineWidth: 1 / max(displayScale, 1))
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(.success, trigger: copyCount)
        .task(id: copyCount) {
            guard copyCount > 0 else { return }
            do {
                try await Task.sleep(nanoseconds: 1_500_000_000)
                copied = false
            } catch {
                // 다시 눌러 새 대기가 시작됐다(그쪽이 되돌린다).
            }
        }
    }

    @ViewBuilder
    private var header: some View {
        if let title {
            let titleText = Text(title)
                .font(Typo.rowMain)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.xs) {
                    titleText
                    actions
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    titleText
                    Spacer(minLength: Space.s)
                    actions
                }
            }
        } else {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                actions
            }
        }
    }

    /// [보내기] [복사]. 글자 버튼은 보이는 높이를 그대로 두고 누르는 영역만 넓힌다(C-3 최소 44).
    private var actions: some View {
        HStack(spacing: Space.l) {
            if sharesText {
                ShareLink(item: copyText) {
                    Text("보내기")
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.accent)
                        .lineLimit(1)
                        .hitArea(vertical: 14, horizontal: 6)
                }
                .accessibilityLabel(commandsOnly ? "명령 보내기" : "보내기")
            }
            Button {
                copy()
            } label: {
                // '복사' → '복사했어요'로 바뀌어도 옆 '보내기'가 밀리지 않게 긴 글로 폭을 잡아 둔다.
                ZStack(alignment: .trailing) {
                    Text("복사했어요")
                        .hidden()
                        .accessibilityHidden(true)
                    Text(copied ? "복사했어요" : "복사")
                        .contentTransition(.opacity)
                }
                .font(Typo.eyebrowStrong)
                .foregroundStyle(Palette.accent)
                .lineLimit(1)
                .hitArea(vertical: 14, horizontal: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(copyLabel)
        }
        .fixedSize()
    }

    private func copy() {
        UIPasteboard.general.string = copyText
        copied = true
        copyCount += 1
        // VoiceOver에 "복사했어요"를 알린다(D-10)
        let message: String = "복사했어요"
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}

// MARK: - ⑫ 토론 줄

/// "Hacker News 토론" + "댓글 279" + 갈매기. 높이 52, surface, 모서리 12.
struct DiscussionRow: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 52
    private let link: LinkItem

    init(_ link: LinkItem) {
        self.link = link
    }

    var body: some View {
        Button {
            model.openURL(link.url)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(link.label)
                    .font(Typo.body)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                if let note = link.note {
                    Text(note)
                        .font(Typo.meta)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(1)
                }
                Spacer(minLength: Space.s)
                Image(systemName: "chevron.right")
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.l)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - ⑤ ⑦ 교차 연결

/// accent 한 줄 + 갈매기(높이 44). "기술 설명 보기 · Strata", "12월 6일 아침 브리핑에 실렸어요"
struct CrossLinkRow: View {
    private let title: String
    private let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 44

    init(title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Text(title)
                    .font(Typo.rowSub.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right")
                    .font(Typo.meta)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - ⑬ 관련 링크

/// 머리말 "관련 링크"(rowMain ink, 질문 칸 제목과 같은 모양) → 8 → 칩 묶음(가독성 명세 3-4).
/// 칩 모양은 주제 칩(TopicChips)과 같다: Capsule, surface, 높이 28, 누르는 영역 44.
/// 칩 안 = 출처 타일 14(모르는 주소는 "web") + 이름(meta ink2, 1줄, 넘치면 가운데를 자름).
/// 가로 스크롤이 아니라 줄바꿈(ChipFlow)으로 링크가 모두 보인다. 칩 최대 폭은 줄 폭이다.
struct LinkChips: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 28
    private let links: [LinkItem]

    init(_ links: [LinkItem]) {
        self.links = links
    }

    /// 칩은 보이는 높이(28)를 지키고 누르는 영역만 44로 넓힌다(C-3).
    private var hitPad: CGFloat {
        max(0, (44 - height) / 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("관련 링크")
                .font(Typo.rowMain)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            ChipFlow(spacing: Space.s) {
                ForEach(Array(links.enumerated()), id: \.offset) { _, link in
                    chip(link)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ link: LinkItem) -> some View {
        Button {
            model.openURL(link.url)
        } label: {
            HStack(spacing: 6) {
                SourceMark(source: link.source ?? "web", size: 14)
                    .accessibilityHidden(true)
                Text(link.label)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, Space.m)
            .frame(height: height)
            .background(Palette.surface, in: Capsule())
            .hitArea(vertical: hitPad)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(link.label)
        .accessibilityAddTraits(.isLink)
    }
}

/// 줄바꿈 배치: 자식을 왼쪽부터 놓다가 줄 폭을 넘으면 다음 줄로 내린다(가로·세로 간격 spacing).
/// 줄 폭보다 긴 자식은 줄 폭으로 제안해 자식이 스스로 줄인다(칩 이름은 가운데를 자름).
private struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(width: bounds.width, subviews: subviews).frames
        for (index, subview) in subviews.enumerated() where index < frames.count {
            let frame = frames[index]
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading,
                          proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    /// 자식마다 자리(줄 시작 왼쪽 위 기준)와 전체 크기. width가 없거나 무한이면 한 줄로 늘어놓은 크기.
    private func arrange(width: CGFloat?, subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        let limit = width.flatMap { $0.isFinite ? max($0, 0) : nil }
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if let limit, size.width > limit {
                size = subview.sizeThatFits(ProposedViewSize(width: limit, height: nil))
                size.width = min(size.width, limit)
            }
            if let limit, x > 0, x + size.width > limit {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        let height = frames.isEmpty ? 0 : y + rowHeight
        return (frames, CGSize(width: limit ?? widest, height: height))
    }
}

// MARK: - ⑭ 근거 줄

struct BasisLine: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Typo.fine)
            .foregroundStyle(Palette.ink3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - ⑧ 주제 칩

/// 높이 28, surface, meta ink2, 가로 스크롤. 누르면 주제 상세(아이패드는 오른쪽 칸에 쌓음).
struct TopicChips: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 28
    private let chips: [TopicChip]

    init(_ chips: [TopicChip]) {
        self.chips = chips
    }

    /// 칩은 보이는 높이(28)를 지키고 누르는 영역만 44로 넓힌다(C-3). 가로 스크롤이 넘친 영역을 자르지 않게
    /// 스크롤 내용을 위아래로 키우고, 바깥 배치는 음수 여백으로 그대로 둔다.
    private var hitPad: CGFloat {
        max(0, (44 - height) / 2)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.s) {
                ForEach(chips) { chip in
                    Button {
                        model.open(.topic(chip.id), origin: .detail)
                    } label: {
                        Text(chip.name)
                            .font(Typo.meta)
                            .foregroundStyle(Palette.ink2)
                            .lineLimit(1)
                            .padding(.horizontal, Space.m)
                            .frame(height: height)
                            .background(Palette.surface, in: Capsule())
                            .hitArea(vertical: hitPad)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .screenGutter()
            .padding(.vertical, hitPad)
        }
        .padding(.vertical, -hitPad)
    }
}

// MARK: - 아래 고정 띠

/// 불투명 canvas + 위 구분선. [저장](폭 112) + [원문 보기](남은 폭, X 글 주소면 "X 글 보기": PrimaryAction).
/// 링크가 없으면 저장이 전체 폭, AX 크기에서는 세로. 주 버튼은 AppModel.openURL로 연다(X 글은 앱 안 X 글 화면, 그 밖은 앱 안 사파리).
/// enabled == false면(찾는 중) 두 버튼을 흐리게 두고 누를 수 없다.
struct ActionBar: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var saveWidth: CGFloat = 112
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 52
    private let entry: SavedEntry?
    private let primary: PrimaryAction?
    private let enabled: Bool

    init(entry: SavedEntry?, primary: PrimaryAction?, enabled: Bool = true) {
        self.entry = entry
        self.primary = primary
        self.enabled = enabled
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var isSaved: Bool {
        guard let entry else { return false }
        return bookmarks.contains(id: entry.id)
    }

    private var showsSave: Bool { entry != nil || !enabled }
    private var showsPrimary: Bool { primary != nil || !enabled }

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            Group {
                if large {
                    VStack(spacing: Space.m) {
                        if showsPrimary { primaryButton }
                        if showsSave { saveButton(fullWidth: true) }
                    }
                } else {
                    HStack(spacing: Space.m) {
                        if showsSave { saveButton(fullWidth: !showsPrimary) }
                        if showsPrimary { primaryButton }
                    }
                }
            }
            .padding(.top, Space.m)
            .padding(.bottom, Space.s)
            .screenGutter()
        }
        .background {
            Palette.canvas
                .ignoresSafeArea(edges: .bottom)
        }
        .disabled(!enabled)
    }

    private func saveButton(fullWidth: Bool) -> some View {
        Button {
            if let entry {
                bookmarks.toggle(entry)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                    .symbolEffect(.bounce, value: isSaved)
                    .symbolEffectsRemoved(reduceMotion)
                Text(isSaved ? "저장됨" : "저장")
                    .lineLimit(1)
            }
            .font(Typo.rowMain)
            .foregroundStyle(enabled ? (isSaved ? Palette.accent : Palette.ink) : Palette.inkDisabled)
            .frame(width: fullWidth ? nil : saveWidth)
            .frame(maxWidth: fullWidth ? CGFloat.infinity : nil, minHeight: height)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .sensoryFeedback(.success, trigger: isSaved)
    }

    private var primaryButton: some View {
        Button {
            if let primary {
                model.openURL(primary.url)
            }
        } label: {
            Text(primary?.title ?? "원문 보기")
                .font(Typo.rowMain)
                .foregroundStyle(enabled ? Palette.onAccent : Palette.inkDisabled)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Space.m)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(enabled ? Palette.accent : Palette.surface,
                            in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}
