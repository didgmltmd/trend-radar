import SwiftUI
import UIKit

// 기술 카드(명세 D-3, 개편 v3 I10). 피드 항목·지난 설명·브리핑 항목·릴리스·저장본·찾는 중·못 찾음을 한 화면에서 그린다.
// 밀어 넣어 연다(아이패드는 오른쪽 칸). 시스템 내비게이션 막대 대신 직접 만든 접히는 머리(C_PushedHeader)를 쓴다:
// 왼쪽 원형 뒤로 · 위 줄 "지금 뜨는 · 1/12" ↔ 스크롤하면 큰 이름이 막대 제목으로 접힘 · 오른쪽 위·아래 넘기기.
// 바탕은 회색 허브(grouped) + 흰 카드(Radius.card). 아래는 떠 있는 알약 띠(저장·공유·원문)다. 원문으로 가는 길은 그 주 버튼 하나뿐이다.
// 복사(UIPasteboard)와 공유는 앱 쪽(이 파일)에서만 한다.

// MARK: - DetailView

struct DetailView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            .pushedHeader(title: headerTitle(phase),
                          eyebrow: paging.flatMap { $0.count > 1 ? $0.title : nil },
                          background: Palette.grouped) {
                if let paging, paging.count > 1 {
                    DetailPagingControl(paging: paging, go: go)
                }
            }
            .background {
                Palette.grouped
                    .ignoresSafeArea()
            }
            .environment(\.groupedScreen, true)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("detail")
            .zoomDestination(id: route.zoomID)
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

    /// 접힌 머리에 보일 이름
    private func headerTitle(_ phase: Phase) -> String {
        guard case .card(let card, _) = phase else { return "" }
        return card.name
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

    struct PagingInfo {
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

    private func pagingInfo(_ phase: Phase) -> PagingInfo? {
        guard case .card(_, let itemID) = phase else { return nil }
        switch route {
        case .item(let ref):
            guard let scope = ref.scope, let id = itemID ?? ref.id,
                  let position = scope.ids.firstIndex(of: id) else { return nil }
            let previous: Route? = position > 0 ? itemRoute(scope.ids[position - 1], scope: scope) : nil
            let next: Route? = position + 1 < scope.ids.count ? itemRoute(scope.ids[position + 1], scope: scope) : nil
            return PagingInfo(label: scope.label, position: position, count: scope.ids.count,
                          previous: previous, next: next)
        case .saved(let ref):
            guard let scope = ref.scope, let position = scope.ids.firstIndex(of: ref.id) else { return nil }
            let previous: Route? = position > 0
                ? Route.saved(SavedRef(id: scope.ids[position - 1], scope: scope)) : nil
            let next: Route? = position + 1 < scope.ids.count
                ? Route.saved(SavedRef(id: scope.ids[position + 1], scope: scope)) : nil
            return PagingInfo(label: scope.label, position: position, count: scope.ids.count,
                          previous: previous, next: next)
        case .briefingItem(let ref):
            let count = sectionCount(ref.section)
            guard ref.index >= 0, ref.index < count else { return nil }
            let previous: Route? = ref.index > 0
                ? Route.briefingItem(BriefingRef(section: ref.section, index: ref.index - 1)) : nil
            let next: Route? = ref.index + 1 < count
                ? Route.briefingItem(BriefingRef(section: ref.section, index: ref.index + 1)) : nil
            return PagingInfo(label: ref.section.title, position: ref.index, count: count,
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

    /// titleLabel: 머리 위 줄에 보이는 넘기기 범위 이름("써 볼 것"). 카드 출처 줄이 같은 이름을 되풀이하지 않게 넘긴다.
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
                if card.saveEntry != nil || card.primary != nil || card.shareURL != nil {
                    ActionBar(entry: card.saveEntry, primary: card.primary, share: card.shareURL)
                }
            }
        case .searching:
            ScrollView {
                ReadableColumn {
                    DetailSkeleton()
                }
            }
            .scrollDisabled(true)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ActionBar(entry: nil, primary: nil, share: nil, enabled: false)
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

// MARK: - 머리 오른쪽 위·아래 넘기기

/// 원형 도구와 같은 높이(36)의 알약 하나에 [위][아래]. 끝이면 흐리게 두고 누를 수 없다. 키보드 ↑↓.
private struct DetailPagingControl: View {
    let paging: DetailView.PagingInfo
    let go: (Route?) -> Void
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 36

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.up", target: paging.previous, label: "이전 기술", key: .upArrow)
            Rectangle()
                .fill(Palette.hairline)
                .frame(width: 1, height: height * 0.45)
                .accessibilityHidden(true)
            arrow("chevron.down", target: paging.next, label: "다음 기술", key: .downArrow)
        }
        .background(Capsule().fill(Palette.card))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(paging.spokenTitle)
    }

    private func arrow(_ symbol: String, target: Route?, label: String, key: KeyEquivalent) -> some View {
        Button {
            go(target)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(target == nil ? Palette.inkDisabled : Palette.ink)
                .frame(width: height + 6, height: height)
                .contentShape(Rectangle())
                .hitArea(vertical: 4)
        }
        .buttonStyle(PressScale(scale: 0.88, pressedTint: false))
        .disabled(target == nil)
        .keyboardShortcut(key, modifiers: [])
        .accessibilityLabel(label)
    }
}

// MARK: - 카드 본문 (D-3 ①~⑭)

/// 위에서 아래로: [바탕 위] 출처 타일·출처 줄 → 큰 이름 → 원문 제목 → 한 줄 설명 → ⑤ 기술 설명 연결
/// → [흰 카드] ⑥ 지표 칸 → ⑦ 브리핑 연결 → ⑧ 주제 칩(주제 흐름 스파크라인) → [흰 카드마다] ⑩ ⑪ 질문 칸 · ⑫ 토론
/// → [흰 카드] ⑬ 관련 링크 → [바탕 위] ⑭ 근거. 카드 바깥 16, 카드 안 20, 카드 사이 12.
private struct DetailCardBody: View {
    let card: CardModel
    /// 머리 위 줄에 보이는 넘기기 범위 이름(없으면 nil). 브리핑 구간 이름과 같으면 ① 출처 줄에서 뺀다.
    let titleLabel: String?
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
                .staggerIn(0)

            // ⑤ 기술 설명 연결(브리핑 항목)
            if let link = card.techLink {
                CrossLinkRow(title: card.techLinkTitle, symbol: "text.book.closed") {
                    model.open(.item(link), origin: .detail)
                }
                .padding(.top, Space.l)
                .cardMargin()
                .staggerIn(1)
            }

            // ⑥ 지표 칸
            if !card.stats.isEmpty {
                StatGrid(cells: card.stats, caption: card.statsCaption)
                    .padding(.top, 20)
                    .cardMargin()
                    .staggerIn(1)
            }

            // ⑦ 브리핑 연결(피드 항목)
            if let mention = card.briefingMention, let title = card.briefingMentionTitle {
                CrossLinkRow(title: title, symbol: "sunrise") {
                    model.goToBriefing(.briefingRow(BriefingRef(section: mention.section, index: mention.index)))
                }
                .padding(.top, Space.m)
                .cardMargin()
                .staggerIn(2)
            }

            // ⑧ 주제 칩(좌우 여백은 가로 스크롤 안에서 넣음)
            if !card.topics.isEmpty {
                TopicChips(card.topics)
                    .padding(.top, Space.l)
                    .staggerIn(2)
            }

            // ⑩ 질문 칸(⑫ 토론은 반응 칸 바로 아래) · ⑬ 관련 링크 · ⑭ 근거
            if card.hasLowerBlocks {
                VStack(alignment: .leading, spacing: Space.m) {
                    ForEach(Array(card.sections.enumerated()), id: \.element.id) { i, section in
                        VStack(alignment: .leading, spacing: Space.m) {
                            QASection(title: section.title, stamp: section.stamp, body: section.body)
                            if section.id == discussionAnchor, let discussion = card.discussion {
                                DiscussionRow(discussion)
                            }
                        }
                        .staggerIn(3 + i)
                    }
                    // 반응 칸이 없으면 토론 줄은 질문 칸들 뒤 제자리
                    if discussionAnchor == nil, let discussion = card.discussion {
                        DiscussionRow(discussion)
                    }
                    if !card.related.isEmpty {
                        LinkChips(card.related)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Space.xl)
                .cardMargin()

                if let basis = card.basis {
                    BasisLine(basis)
                        .padding(.top, Space.l)
                        .cardGutter()
                }
            }
        }
        .padding(.bottom, Space.xl)
    }

    /// 바탕 위 머리글: 출처 타일 + 출처 줄 / 큰 이름(접히는 머리의 기준) / 원문 제목 / 한 줄 설명
    private var hero: some View {
        let sourceLine = card.sourceLine(titleLabel: titleLabel)
        return VStack(alignment: .leading, spacing: 0) {
            // ① 출처 줄
            if !sourceLine.isEmpty {
                HStack(spacing: Space.s) {
                    mark
                    Text(sourceLine)
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(2)
                }
                .padding(.top, Space.s)
            }

            // ② 이름(스크롤하면 머리 막대 제목으로 접힌다)
            Text(card.name)
                .font(Typo.headerTitle)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Space.m)
                .accessibilityAddTraits(.isHeader)
                .pushedHeaderTitle()

            // ③ 원문 제목
            if let original = card.originalTitle {
                Text(original)
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink3)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.xs)
            }

            // ④ 한 줄 설명 / 안내 / 받기 실패
            deckView
        }
        .screenGutter()
    }

    @ViewBuilder
    private var deckView: some View {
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
                .buttonStyle(PressScale(scale: 0.94, pressedTint: false))
            }
            .font(Typo.rowSub)
            .padding(.top, Space.m)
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
        } else if let deck = card.deck {
            Text(deck)
                .font(Typo.deck)
                .foregroundStyle(Palette.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Space.m)
        }
    }

    /// 토론 줄을 붙일 반응 칸 id(없으면 nil)
    private var discussionAnchor: String? {
        card.discussionAnchor
    }

    /// 출처 타일(브리핑 항목은 브리핑 표시). 줄 안에서는 이름 글자가 있어 VoiceOver에서 숨긴다.
    @ViewBuilder
    private var mark: some View {
        if card.isBriefing {
            DetailBriefingMark(size: 24)
                .accessibilityHidden(true)
        } else if !card.source.isEmpty {
            SourceMark(source: card.source, size: 24)
                .accessibilityHidden(true)
        }
    }
}

/// 브리핑 항목의 표시: SourceMark와 같은 옅은 면 타일(accent)에 sunrise.
struct DetailBriefingMark: View {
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

// MARK: - 찾는 중

/// 찾는 중 자리: 받은 화면과 같은 배치(바탕 위 머리글 → 흰 지표 카드 → 흰 질문 카드). 바탕 위 막대는 card 색, 카드 안 막대는 cardInset.
/// 높이는 같은 글자 스타일·줄 수로 잡는다. 맥박은 통째로 준다(움직임 줄이기면 멈춤).
private struct DetailSkeleton: View {
    @ScaledMetric(relativeTo: .title3) private var statHeight: CGFloat = 76

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                bar(Typo.eyebrowStrong, fraction: 0.35, onCard: false)
                    .padding(.top, Space.s)
                bar(Typo.headerTitle, fraction: 0.6, onCard: false)
                    .padding(.top, Space.m)
                bar(Typo.deck, fraction: 1, onCard: false)
                    .padding(.top, Space.m)
                bar(Typo.deck, fraction: 0.7, onCard: false)
                    .padding(.top, Space.xs)
            }
            .screenGutter()

            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(Palette.card)
                .frame(height: statHeight + 40)
                .padding(.top, 20)
                .cardMargin()

            VStack(alignment: .leading, spacing: 0) {
                bar(Typo.rowMain, fraction: 0.4, onCard: true)
                bar(Typo.body, fraction: 1, onCard: true)
                    .padding(.top, Space.m)
                bar(Typo.body, fraction: 0.85, onCard: true)
                    .padding(.top, Space.xs)
                bar(Typo.body, fraction: 0.6, onCard: true)
                    .padding(.top, Space.xs)
            }
            .padding(20)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .padding(.top, Space.xl)
            .cardMargin()
        }
        .modifier(SkeletonPulse())
        .accessibilityElement()
        .accessibilityLabel("불러오는 중")
    }

    /// 글자 한 줄 높이의 막대(보이지 않는 글자로 높이를 잡는다)
    private func bar(_ font: Font, fraction: CGFloat, onCard: Bool) -> some View {
        Text(" ")
            .font(font)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hidden()
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(onCard ? Palette.cardInset : Palette.card)
                        .frame(width: geo.size.width * fraction)
                        .padding(.vertical, 3)
                }
            }
    }
}

// MARK: - ⑥ 지표 칸

/// 흰 카드 하나에 칸 1~3개를 같은 폭으로(사이는 세로 구분선). 값은 굴러가는 숫자(stat, 늘어난 값 accent),
/// 설명 fine ink2. '지금 뜨는 목록에' 칸(상태)에는 신호점이 맥박 친다. 아래 기준 시각(fine ink3).
/// AX 크기에서는 칸을 세로로 쌓는다(사이는 가로 구분선).
struct StatGrid: View {
    private let cells: [StatCell]
    private let caption: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var minHeight: CGFloat = 52

    init(cells: [StatCell], caption: String?) {
        self.cells = cells
        self.caption = caption
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                        if i > 0 {
                            Hairline()
                                .padding(.vertical, Space.m)
                        }
                        cellView(cell)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                        if i > 0 {
                            Hairline(axis: .vertical)
                                .padding(.horizontal, Space.m)
                        }
                        cellView(cell)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let caption {
                Text(caption)
                    .font(Typo.fine)
                    .foregroundStyle(Palette.ink3)
                    .padding(.top, Space.m)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func cellView(_ cell: StatCell) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .center, spacing: 6) {
                RollingNumber(value: Self.number(cell.value), text: cell.value, font: Typo.stat,
                              color: cell.emphasized ? Palette.accent : Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if Self.isStatus(cell) {
                    Blip(color: cell.emphasized ? Palette.signal : Palette.accent, size: 7)
                }
            }
            if !cell.caption.isEmpty {
                Text(cell.caption)
                    .font(Typo.fine)
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    /// 굴러가는 숫자의 기준 값: 글 속 숫자만(“+3,341” → 3341, “3일째” → 3). 숫자가 없으면 0.
    private static func number(_ text: String) -> Double {
        Double(text.filter { $0.isNumber }) ?? 0
    }

    /// 지금 뜨는 목록의 상태 칸(“오늘 처음”·“3일째”)
    private static func isStatus(_ cell: StatCell) -> Bool {
        cell.caption == "지금 뜨는 목록에"
    }
}

// MARK: - ⑩ 질문 칸

/// 흰 카드 하나(안쪽 20, 모서리 20). 제목 줄(rowMain ink | 오른쪽 stamp fine ink3 | 접기 갈매기)을 누르면 본문이 부드럽게 접히고 펼쳐진다
/// (처음에는 펼침, 움직임 줄이기면 짧은 페이드). 제목이 없으면 본문만.
/// 본문(가독성 명세 3-4): 1문장 = 한 문단, 2문장 이상 = 문장마다 단락(점 없음, 사이 12), 어디에 쓰나요 = 점 목록. 모두 body ink2, 고를 수 있음.
/// 해 보기(명령 칸·문장 칸)는 TryItSection이 그린다: 제목 줄 오른쪽에 [보내기][복사], 상자에는 글만.
struct QASection: View {
    private let title: String?
    private let stamp: String?
    private let content: CardSection.Body
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = true

    init(title: String?, stamp: String? = nil, body: CardSection.Body) {
        self.title = title
        self.stamp = stamp
        self.content = body
    }

    var body: some View {
        Group {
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
                VStack(alignment: .leading, spacing: 0) {
                    if let title {
                        Button {
                            withAnimation(reduceMotion ? Motion.fade : Motion.disclose) {
                                expanded.toggle()
                            }
                        } label: {
                            titleRow(title)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScale(scale: 0.98, cornerRadius: Radius.tile, pressedTint: false))
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityValue(expanded ? "펼침" : "접힘")
                    }
                    if expanded || title == nil {
                        contentView
                            .padding(.top, title == nil ? 0 : Space.m)
                            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .offset(y: -8)))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    /// 제목 | stamp | 갈매기. 큰 글씨(AX)에서는 stamp를 제목 아래로 내린다.
    @ViewBuilder
    private func titleRow(_ title: String) -> some View {
        let titleText = Text(title)
            .font(Typo.rowMain)
            .foregroundStyle(Palette.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        let chevron = Image(systemName: "chevron.down")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Palette.ink3)
            .rotationEffect(.degrees(expanded ? 0 : -90))
            .accessibilityHidden(true)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    titleText
                    Spacer(minLength: Space.s)
                    chevron
                }
                if let stamp {
                    Text(stamp)
                        .font(Typo.fine)
                        .foregroundStyle(Palette.ink3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                titleText
                Spacer(minLength: Space.s)
                if let stamp {
                    Text(stamp)
                        .font(Typo.fine)
                        .foregroundStyle(Palette.ink3)
                        .lineLimit(1)
                }
                chevron
            }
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

/// 명령 칸의 글: 가로 스크롤(원문 줄 유지), 줄 간격 4. 상자·[보내기][복사]는 TryItSection이 둘러싼다.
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
                .lineSpacing(4)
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

/// 해 보기 칸 한 벌(흰 카드 안): 제목 줄("해 보기" rowMain ink | 오른쪽 끝 [보내기] [복사] 작은 알약) → 12 → 글 상자.
/// 상자 = cardInset, 모서리 14, 안쪽 14, 맨 위에 명령 칸이면 ">_" 표시. 상자 안에는 글만 둔다.
/// [복사] → 1.5초 "복사했어요"(기호가 체크로) + 촉감 + VoiceOver 알림. 글이 바뀌어도 옆 [보내기]가 밀리지 않게 폭을 잡아 둔다.
/// commandsOnly면 복사·보내기가 상자 안 문장이 아니라 명령만 다룬다(VoiceOver "명령 복사"·"명령 보내기").
/// 큰 글씨(AX)에서는 버튼을 제목 아래 줄로 내린다. 제목이 없으면 버튼만 오른쪽 끝에 둔다.
private struct TryItSection<Content: View>: View {
    private let title: String?
    private let copyText: String
    private let sharesText: Bool
    private let commandsOnly: Bool
    private let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var pillHeight: CGFloat = 30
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
        VStack(alignment: .leading, spacing: Space.m) {
            header
            content
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.cardInset, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(.success, trigger: copyCount)
        .task(id: copyCount) {
            guard copyCount > 0 else { return }
            do {
                try await Task.sleep(nanoseconds: 1_500_000_000)
                withAnimation(reduceMotion ? Motion.fade : Motion.select) {
                    copied = false
                }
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
                VStack(alignment: .leading, spacing: Space.s) {
                    titleText
                    actions
                }
            } else {
                HStack(alignment: .center, spacing: Space.s) {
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

    /// [보내기] [복사] 작은 알약(높이 30, 누르는 영역 44).
    private var actions: some View {
        HStack(spacing: Space.s) {
            if sharesText {
                ShareLink(item: copyText) {
                    pill(symbol: "paperplane", text: "보내기", widthText: "보내기")
                }
                .buttonStyle(PressScale(scale: 0.94, pressedTint: false))
                .accessibilityLabel(commandsOnly ? "명령 보내기" : "보내기")
            }
            Button {
                copy()
            } label: {
                pill(symbol: copied ? "checkmark" : "doc.on.doc", text: copied ? "복사했어요" : "복사",
                     widthText: "복사했어요")
            }
            .buttonStyle(PressScale(scale: 0.94, pressedTint: false))
            .accessibilityLabel(copyLabel)
        }
        .fixedSize()
    }

    /// 기호 + 글 알약. widthText로 폭을 잡아 글이 바뀌어도 폭이 그대로다.
    private func pill(symbol: String, text: String, widthText: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
            ZStack(alignment: .leading) {
                Text(widthText)
                    .hidden()
                    .accessibilityHidden(true)
                Text(text)
                    .contentTransition(.opacity)
            }
        }
        .font(Typo.eyebrowStrong)
        .foregroundStyle(Palette.accent)
        .lineLimit(1)
        .padding(.horizontal, Space.m)
        .frame(height: pillHeight)
        .background(Palette.accentSoft, in: Capsule())
        .hitArea(vertical: max(0, (44 - pillHeight) / 2))
    }

    private func copy() {
        UIPasteboard.general.string = copyText
        withAnimation(reduceMotion ? Motion.fade : Motion.select) {
            copied = true
        }
        copyCount += 1
        // VoiceOver에 "복사했어요"를 알린다(D-10)
        let message: String = "복사했어요"
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}

// MARK: - ⑫ 토론 줄

/// 흰 카드 한 줄(높이 56, 모서리 20): 말풍선 타일 + "Hacker News 토론" + "댓글 279" + 갈매기. 누르면 0.97 눌림.
struct DiscussionRow: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 56
    private let link: LinkItem

    init(_ link: LinkItem) {
        self.link = link
    }

    var body: some View {
        Button {
            model.openURL(link.url)
        } label: {
            HStack(spacing: Space.m) {
                LinkTile(symbol: "bubble.left.and.bubble.right.fill")
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text(link.label)
                        .font(Typo.rowMain)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    if let note = link.note {
                        Text(note)
                            .font(Typo.meta)
                            .foregroundStyle(Palette.ink3)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: Space.s)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.l)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(PressScale(cornerRadius: Radius.card))
        .accessibilityElement(children: .combine)
    }
}

/// 줄 앞 작은 타일(28, accentSoft 바탕 + accent 기호). 토론·교차 연결 줄에 쓴다.
private struct LinkTile: View {
    let symbol: String
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Palette.accent)
            .frame(width: side, height: side)
            .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: side * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - ⑤ ⑦ 교차 연결

/// 흰 카드 한 줄(높이 52, 모서리 14): 타일 + accent 글 + 갈매기. "기술 설명 보기 · Strata", "12월 6일 아침 브리핑에 실렸어요"
struct CrossLinkRow: View {
    private let title: String
    private let symbol: String
    private let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 52

    init(title: String, symbol: String = "arrow.right", action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.m) {
                LinkTile(symbol: symbol)
                Text(title)
                    .font(Typo.rowSub.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: Space.s)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.l)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        }
        .buttonStyle(PressScale(cornerRadius: Radius.tile))
    }
}

// MARK: - ⑬ 관련 링크

/// 흰 카드(안쪽 20): 머리말 "관련 링크"(rowMain ink) → 12 → 칩 묶음(가독성 명세 3-4).
/// 칩 = Capsule, cardInset, 높이 32, 누르는 영역 44, 누르면 살짝 눌림(PressScale).
/// 칩 안 = 출처 타일 16(모르는 주소는 "web") + 이름(meta ink2, 1줄, 넘치면 가운데를 자름).
/// 가로 스크롤이 아니라 줄바꿈(ChipFlow)으로 링크가 모두 보인다. 칩 최대 폭은 줄 폭이다.
struct LinkChips: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 32
    private let links: [LinkItem]

    init(_ links: [LinkItem]) {
        self.links = links
    }

    /// 칩은 보이는 높이(32)를 지키고 누르는 영역만 44로 넓힌다(C-3).
    private var hitPad: CGFloat {
        max(0, (44 - height) / 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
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
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func chip(_ link: LinkItem) -> some View {
        Button {
            model.openURL(link.url)
        } label: {
            HStack(spacing: 6) {
                SourceMark(source: link.source ?? "web", size: 16)
                    .accessibilityHidden(true)
                Text(link.label)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.leading, Space.s)
            .padding(.trailing, Space.m)
            .frame(height: height)
            .background(Palette.cardInset, in: Capsule())
            .hitArea(vertical: hitPad)
        }
        .buttonStyle(PressScale(scale: 0.95, cornerRadius: height / 2))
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

/// 가로 스크롤 칩(높이 34, 흰 card 알약). 칩 = 주제 이름(meta ink) + 그 주제의 최근 흐름 스파크라인(처음 보일 때 왼쪽에서 그려짐).
/// 항목 하나에는 날짜별 값이 없으므로 그림은 그 항목이 속한 주제의 실제 계열(feed.topics[].series)만 쓴다(값을 지어내지 않음).
/// 평소보다 많으면 accent 선. 계열이 2점 미만이면 이름만. 누르면 주제 상세(아이패드는 오른쪽 칸에 쌓음).
struct TopicChips: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 34
    @ScaledMetric(relativeTo: .footnote) private var sparkWidth: CGFloat = 30
    private let chips: [TopicChip]

    init(_ chips: [TopicChip]) {
        self.chips = chips
    }

    /// 칩은 보이는 높이(34)를 지키고 누르는 영역만 44로 넓힌다(C-3). 가로 스크롤이 넘친 영역을 자르지 않게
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
                        label(chip)
                    }
                    .buttonStyle(PressScale(scale: 0.95, cornerRadius: height / 2))
                    .accessibilityLabel(spoken(chip))
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, hitPad)
        }
        .padding(.vertical, -hitPad)
    }

    private func label(_ chip: TopicChip) -> some View {
        let found = findTopic(chip.id)
        let values = found?.series.map { $0.value } ?? []
        return HStack(spacing: Space.s) {
            Text(chip.name)
                .font(Typo.meta.weight(.medium))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            if values.count >= 2 {
                Sparkline(values: values, emphasized: rising(found))
                    .frame(width: sparkWidth, height: height * 0.42)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: height)
        .background(Palette.card, in: Capsule())
        .hitArea(vertical: hitPad)
    }

    private func findTopic(_ id: String) -> Topic? {
        model.snapshot.feed?.topics.first { $0.id == id }
    }

    private func rising(_ topic: Topic?) -> Bool {
        guard let topic, case .up = TopicMath.trend(topic) else { return false }
        return true
    }

    /// "코딩 에이전트 주제, 평소보다 7건 많아요"
    private func spoken(_ chip: TopicChip) -> String {
        guard let found = findTopic(chip.id) else { return chip.name }
        return chip.name + " 주제, " + TopicMath.sentence(found)
    }
}

// MARK: - 아래 떠 있는 띠

/// 떠 있는 알약(명세 I10): 불투명 raised 바탕 + 그림자(Elevation.float), 좌우 16, 높이 64.
/// [저장](기호 + 글, 누르면 북마크가 채워지며 saveFlight·성공 햅틱) [공유](원형) [원문 보기](남은 폭, accent, X 글 주소면 "X 글 보기").
/// 링크가 없으면 주 버튼이 빠지고 저장이 남은 폭을 채운다. AX 크기에서는 세로로 쌓은 둥근 판(모서리 20).
/// 주 버튼은 AppModel.openURL로 연다(X 글은 앱 안 X 글 화면, 그 밖은 앱 안 사파리).
/// enabled == false면(찾는 중) 버튼을 흐리게 두고 누를 수 없다.
struct ActionBar: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 52
    private let entry: SavedEntry?
    private let primary: PrimaryAction?
    private let share: URL?
    private let enabled: Bool

    init(entry: SavedEntry?, primary: PrimaryAction?, share: URL?, enabled: Bool = true) {
        self.entry = entry
        self.primary = primary
        self.share = share
        self.enabled = enabled
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var isSaved: Bool {
        guard let entry else { return false }
        return bookmarks.contains(id: entry.id)
    }

    private var showsSave: Bool { entry != nil || !enabled }
    private var showsShare: Bool { share != nil || !enabled }
    private var showsPrimary: Bool { primary != nil || !enabled }

    var body: some View {
        Group {
            if large {
                VStack(spacing: Space.s) {
                    if showsPrimary { primaryButton }
                    if showsSave { saveButton(fill: true) }
                    if showsShare { shareButton(fill: true) }
                }
                .padding(Space.s)
                .background {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .fill(Palette.raised)
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .strokeBorder(Palette.hairline, lineWidth: 0.5)
                        }
                        .elevation(Elevation.float)
                }
            } else {
                HStack(spacing: 6) {
                    if showsSave { saveButton(fill: !showsPrimary) }
                    if showsShare { shareButton(fill: false) }
                    if showsPrimary { primaryButton }
                }
                .padding(6)
                .background {
                    Capsule()
                        .fill(Palette.raised)
                        .overlay {
                            Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5)
                        }
                        .elevation(Elevation.float)
                }
            }
        }
        .frame(maxWidth: sizeClass == .regular ? 520 : CGFloat.infinity)
        .padding(.horizontal, Space.l)
        .padding(.top, Space.s)
        .padding(.bottom, Space.s)
        .disabled(!enabled)
    }

    private func saveButton(fill: Bool) -> some View {
        Button {
            if let entry {
                withAnimation(reduceMotion ? Motion.fade : Motion.select) {
                    bookmarks.toggle(entry)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isSaved)
                    .symbolEffectsRemoved(reduceMotion)
                // '저장' ↔ '저장됨'으로 바뀌어도 폭이 그대로
                ZStack {
                    Text("저장됨")
                        .hidden()
                        .accessibilityHidden(true)
                    Text(isSaved ? "저장됨" : "저장")
                }
                .lineLimit(1)
            }
            .font(Typo.rowMain)
            .foregroundStyle(enabled ? (isSaved ? Palette.accent : Palette.ink) : Palette.inkDisabled)
            .padding(.horizontal, 18)
            .frame(maxWidth: fill ? CGFloat.infinity : nil, minHeight: height)
            .background(isSaved ? Palette.accentSoft : Palette.cardInset, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale(scale: 0.95, pressedTint: false))
        .saveFlight(when: isSaved)
        .accessibilityLabel(isSaved ? "저장됨" : "저장")
        .accessibilityHint(isSaved ? "누르면 저장을 취소해요" : "")
    }

    @ViewBuilder
    private func shareButton(fill: Bool) -> some View {
        let label = Image(systemName: "square.and.arrow.up")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(enabled ? Palette.ink : Palette.inkDisabled)
            .frame(width: fill ? nil : height, height: height)
            .frame(maxWidth: fill ? CGFloat.infinity : nil)
            .background(Palette.cardInset, in: Capsule())
            .contentShape(Capsule())
        if let share {
            ShareLink(item: share) {
                label
            }
            .buttonStyle(PressScale(scale: 0.92, pressedTint: false))
            .accessibilityLabel("공유")
        } else {
            label
                .accessibilityLabel("공유")
        }
    }

    private var primaryButton: some View {
        Button {
            if let primary {
                model.openURL(primary.url)
            }
        } label: {
            HStack(spacing: 6) {
                Text(primary?.title ?? "원문 보기")
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 13, weight: .bold))
                    .accessibilityHidden(true)
            }
            .font(Typo.rowMain)
            .foregroundStyle(enabled ? Palette.onAccent : Palette.inkDisabled)
            .padding(.horizontal, Space.l)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(enabled ? Palette.accent : Palette.cardInset, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale(scale: 0.96, pressedTint: false))
    }
}
