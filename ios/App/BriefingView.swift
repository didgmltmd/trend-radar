import SwiftUI

// 브리핑 탭(가독성 명세 3-1, 바탕 명세 D-1), 참고할 것 목록(D-1-2), 끝맺음 상자(D-1 ⑦).
// 하루 → 항목(써 볼 것 등) → 기술 카드. 화면은 TabShell 안의 목록 내용만 그리고, 이동은 모델(open, goToNews)로만 한다.
// 브리핑 탭은 허브 화면이라 회색 바탕(grouped) 위에 구역 하나 = 흰 카드 하나(SectionCard)로 짠다.
// 순서: 상태 줄(cardGutter) → 핵심 정리 → 써 볼 것 → 지켜볼 것 → 참고할 것(한 줄로 접음) → 끝맺음 상자. 빈 구역은 카드를 그리지 않는다.
// 줄(HeadlineItem·BriefRow)은 좌우 여백을 스스로 넣으므로(카드 안에서는 16) 카드 가장자리까지 붙인다.

struct BriefingView: View {
    var body: some View {
        TabShell(tab: .briefing, grouped: true) {
            BriefingScreen()
        }
    }
}

// MARK: - 구역 기호

/// 브리핑 구역 머리의 accent 기호(가독성 명세 3-1). 기호는 브리핑 구역 머리에만 둔다(6절).
/// 참고할 것은 books.vertical(bookmark는 저장 기호라 피한다). 핵심 정리는 BriefingScreen.headlineSymbol.
extension BriefingSection {
    var symbol: String {
        switch self {
        case .tryNow: return "hammer"
        case .watch: return "eye"
        case .reference: return "books.vertical"
        }
    }
}

// MARK: - 브리핑 화면

/// TabShell의 NavigationStack 안에서 그려진다(환경 navOrigin을 안에서 읽으려고 따로 둠).
private struct BriefingScreen: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.navOrigin) private var origin
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 마지막으로 맨 위로 올린 briefingResetToken(다른 탭에 있을 때 온 것도 나타날 때 처리)
    @State private var handledResetToken = 0

    /// 핵심 정리 카드의 제목·기호(구역 기호는 BriefingSection.symbol)
    private static let headlineTitle = "핵심 정리"
    private static let headlineSymbol = "sunrise"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // 큰 탭 이름(스크롤 머리, 개편 v3)
                    ScrollHeaderTitle()
                    Color.clear
                        .frame(height: 0)
                        .id(BriefingAnchor.top)
                    // 첫 받기의 회색 자리 → 받은 브리핑은 0.25초 투명도로 바꾼다(D-0-3).
                    ZStack(alignment: .top) {
                        page
                    }
                    .animation(.easeInOut(duration: 0.25), value: model.snapshot.briefing != nil)
                }
            }
            .scrollHeaderSource()
            .headerRefreshable {
                await model.refresh(force: true, quiet: true)
            }
            // 딥링크(today?h=)·교차 연결(브리핑에 실렸어요)로 온 줄까지 스크롤한다. 비춤은 줄이 스스로 한다.
            .task(id: model.highlight) {
                await scrollToHighlight(proxy)
            }
            // 브리핑 위젯 머리 줄(today)마다 맨 위로(B-4). 화면이 나타날 때와 번호가 바뀔 때 본다.
            .task(id: model.briefingResetToken) {
                await scrollToTopIfReset(proxy)
            }
        }
        .tabRootTitle("브리핑")
    }

    // MARK: 상태별 화면

    @ViewBuilder
    private var page: some View {
        if let briefing = model.snapshot.briefing {
            content(briefing)
        } else if model.loading || !model.refreshedThisLaunch {
            // 처음 받는 중(캐시 없음): 날짜 줄 자리는 상태 줄이 "아침 브리핑을 받는 중이에요"를 낸다.
            // 카드 모양 자리(BriefingSkeleton)는 받은 화면과 같이 상태 줄 아래 12에서 시작한다.
            ReadableColumn {
                VStack(alignment: .leading, spacing: 0) {
                    statusLine
                    SkeletonRows(.briefing)
                }
            }
        } else {
            // 회색 바탕 가운데. 버튼 바탕은 EmptyState가 groupedScreen을 보고 card로 칠한다.
            emptyState
                .containerRelativeFrame(.vertical)
        }
    }

    /// 날짜 줄(상태 줄 자리). 카드 밖 글이라 카드 안 글과 세로줄을 맞춘다(cardGutter 32).
    /// 지난 날짜는 중립색, 경고색은 받기 실패에만(StatusLine이 정함).
    private var statusLine: some View {
        StatusLine(kind: .briefing)
            .cardGutter()
            .padding(.top, Space.xs)
    }

    /// 브리핑이 없을 때 원인별 한 문장과 행동 하나(D-1 상태 표, D-7).
    @ViewBuilder
    private var emptyState: some View {
        switch model.snapshot.briefingFailure {
        case .offline?:
            EmptyState(title: "인터넷에 연결되지 않았어요",
                       message: "연결되면 아침 브리핑을 받아 올게요",
                       action: retryAction)
        case .notFound?:
            EmptyState(title: "아직 올라온 브리핑이 없어요",
                       message: "올라오면 여기에 보여 드려요",
                       action: EmptyAction(title: "지금 뜨는 기술 보기", run: { model.goToNews(.hot, filter: .all) }))
        case .decode?:
            EmptyState(title: "브리핑을 읽지 못했어요",
                       message: "잠시 뒤 다시 받아 볼게요",
                       action: retryAction)
        default:
            // 서버 오류 등(D-6 출처 상태의 문구와 같은 말)
            EmptyState(title: "브리핑을 받지 못했어요", action: retryAction)
        }
    }

    private var retryAction: EmptyAction {
        EmptyAction(title: "다시 받기", run: { Task { await model.refresh(force: true) } })
    }

    // MARK: 내용

    /// 화면에 그릴 카드(순서대로). 빈 구역은 넣지 않는다. 끝맺음 상자는 feed가 있을 때만.
    private enum Card: Hashable {
        case headline, tryNow, watch, reference, end
    }

    private func cards(_ b: Briefing) -> [Card] {
        var list: [Card] = []
        if !b.headline.isEmpty { list.append(.headline) }
        if !b.tryNow.isEmpty { list.append(.tryNow) }
        if !b.watch.isEmpty { list.append(.watch) }
        if !b.reference.isEmpty { list.append(.reference) }
        if newTodayCount != nil { list.append(.end) }
        return list
    }

    private func content(_ b: Briefing) -> some View {
        ReadableColumn {
            VStack(alignment: .leading, spacing: 0) {
                statusLine
                // 카드 사이 12, 첫 카드는 상태 줄 아래 12. 순차 등장은 카드 하나에 건다(빈 카드가 먼저 보이지 않게).
                VStack(alignment: .leading, spacing: Space.m) {
                    ForEach(Array(cards(b).enumerated()), id: \.element) { order, card in
                        cardView(card, b)
                            .appearIn(order)
                    }
                }
                .padding(.top, Space.m)
            }
            .padding(.bottom, 48)
        }
    }

    @ViewBuilder
    private func cardView(_ card: Card, _ b: Briefing) -> some View {
        switch card {
        case .headline:
            // 핵심 정리: 짧은 제목 2줄(headlineShort, 없으면 첫 문장) + 펼치면 단락. 하나만 펼친다.
            SectionCard(Self.headlineTitle, symbol: Self.headlineSymbol) {
                ForEach(b.headline.indices, id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    HeadlineItem(index: i,
                                 title: BriefingText.widgetLine(b, i),
                                 paragraph: b.headline[i],
                                 isExpanded: model.expandedHeadline == i,
                                 isHighlighted: model.highlight == .headline(i),
                                 toggle: { toggleHeadline(i) })
                        .id(BriefingAnchor.headline(i))
                }
            }
        case .tryNow:
            // 써 볼 것: 미리 보기 = summary
            SectionCard(BriefingSection.tryNow.title, symbol: BriefingSection.tryNow.symbol) {
                ForEach(b.tryNow.indices, id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    briefRow(BriefingRef(section: .tryNow, index: i),
                             title: b.tryNow[i].name,
                             preview: Self.previewText(b.tryNow[i].summary),
                             links: b.tryNow[i].links)
                }
            }
        case .watch:
            // 지켜볼 것: 미리 보기 = 첫 문장
            SectionCard(BriefingSection.watch.title, symbol: BriefingSection.watch.symbol) {
                ForEach(b.watch.indices, id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    briefRow(BriefingRef(section: .watch, index: i),
                             title: b.watch[i].name,
                             preview: BriefingText.lede(b.watch[i].text),
                             links: b.watch[i].links)
                }
            }
        case .reference:
            // 참고할 것: 한 줄로 접고 목록으로 밀어 넣는다. 개수는 머리 오른쪽에만.
            SectionCard(BriefingSection.reference.title, symbol: BriefingSection.reference.symbol,
                        trailing: "\(b.reference.count)개") {
                Button {
                    model.open(.referenceList, origin: origin)
                } label: {
                    BriefingReferenceRow(names: b.reference.map(\.name))
                }
                .buttonStyle(RowPressStyle())
                .highlighted(referenceHighlighted)
                .id(BriefingAnchor.references)
            }
        case .end:
            // 끝맺음 상자: 소식 탭 '오늘 처음' 칩으로(숫자 = 도착한 화면의 개수). feed가 없으면 cards에서 빠진다.
            if let newCount = newTodayCount {
                BriefingEndBox(newCount: newCount) {
                    model.goToNews(.hot, filter: newCount > 0 ? .newToday : .all)
                }
                .cardMargin()
            }
        }
    }

    /// 써 볼 것·지켜볼 것 줄. 누르면 그 항목의 기술 카드(아이패드는 오른쪽 칸). 타일은 첫 링크의 출처(없으면 웹).
    private func briefRow(_ ref: BriefingRef, title: String, preview: String, links: [String]) -> some View {
        let route = Route.briefingItem(ref)
        return Button {
            model.open(route, origin: origin)
        } label: {
            BriefRow(title: title,
                     preview: preview,
                     source: BriefRow.source(links),
                     isSelected: model.isSelected(route, in: .briefing))
        }
        .buttonStyle(RowPressStyle())
        .highlighted(model.highlight == .briefingRow(ref))
        .id(BriefingAnchor.row(ref))
    }

    private func toggleHeadline(_ i: Int) {
        model.expandedHeadline = model.expandedHeadline == i ? nil : i
    }

    /// 참고할 것 항목으로 온 비춤은 그 목록 대신 이 한 줄을 비춘다.
    private var referenceHighlighted: Bool {
        if case .briefingRow(let ref)? = model.highlight, ref.section == .reference { return true }
        return false
    }

    /// 지금 뜨는 기술 중 오늘 처음 잡힌 수(소식 탭 '오늘 처음' 칩과 같은 기준). feed가 없으면 nil.
    private var newTodayCount: Int? {
        guard let feed = model.snapshot.feed else { return nil }
        return feed.hot.filter { $0.isNew == true }.count
    }

    @MainActor
    private func scrollToTopIfReset(_ proxy: ScrollViewProxy) async {
        let token = model.briefingResetToken
        guard token != handledResetToken else { return }
        handledResetToken = token
        // 탭을 바꾸거나 스택을 비운 직후라 배치가 한 번 끝난 뒤 올린다.
        await Task.yield()
        proxy.scrollTo(BriefingAnchor.top, anchor: .top)
    }

    @MainActor
    private func scrollToHighlight(_ proxy: ScrollViewProxy) async {
        guard let target = model.highlight else { return }
        // 탭을 바꾸거나 스택을 비운 직후라 배치가 한 번 끝난 뒤 스크롤한다.
        await Task.yield()
        withAnimation(reduceMotion ? nil : Motion.disclose) {
            proxy.scrollTo(BriefingAnchor(target), anchor: .center)
        }
    }

    /// 써 볼 것 미리 보기: 줄바꿈을 한 칸 띄어쓰기로(글은 고치지 않고 BriefRow가 2줄에서 자른다).
    private static func previewText(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

/// 스크롤 대상. 참고할 것 항목은 이 화면에 없으므로 '참고할 것' 한 줄로 모은다.
private enum BriefingAnchor: Hashable {
    case top
    case headline(Int)
    case row(BriefingRef)
    case references

    init(_ target: HighlightTarget) {
        switch target {
        case .headline(let i):
            self = .headline(i)
        case .briefingRow(let ref):
            self = ref.section == .reference ? .references : .row(ref)
        }
    }
}

// MARK: - 참고할 것 목록 (D-1-2)

/// 브리핑 탭에서 밀어 넣는 목록(아이패드는 왼쪽 스택, 흰 바탕). 줄을 누르면 그 항목의 기술 카드.
/// 줄은 브리핑 탭의 써 볼 것·지켜볼 것과 같은 BriefRow(출처 타일 + 이름, 미리 보기 = 첫 문장)다.
struct ReferenceListView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.navOrigin) private var origin
    @Environment(\.appTab) private var tab

    var body: some View {
        ScrollView {
            ReadableColumn {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(notes.indices, id: \.self) { i in
                        if i > 0 { Hairline().screenGutter() }
                        row(BriefingRef(section: .reference, index: i), note: notes[i])
                    }
                }
                .padding(.top, Space.xs)
                .padding(.bottom, 48)
            }
        }
        .navigationTitle(BriefingSection.reference.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var notes: [BriefingNote] {
        model.snapshot.briefing?.reference ?? []
    }

    private func row(_ ref: BriefingRef, note: BriefingNote) -> some View {
        let route = Route.briefingItem(ref)
        return Button {
            model.open(route, origin: origin)
        } label: {
            BriefRow(title: note.name,
                     preview: BriefingText.lede(note.text),
                     source: BriefRow.source(note.links),
                     isSelected: model.isSelected(route, in: tab))
        }
        .buttonStyle(RowPressStyle())
        .highlighted(model.highlight == .briefingRow(ref))
    }
}

// MARK: - 끝맺음 상자 (D-1 ⑦)

/// 회색 브리핑 화면 위 흰 상자(card), 모서리 16, 안쪽 16, 최소 높이 64(글자와 함께 커짐). 카드 바깥 여백은 화면이 준다(cardMargin).
/// newCount > 0: "오늘 처음 잡힌 기술 N개" / "소식에서 보기". 0이거나 모르면 "지금 뜨는 기술 보기".
struct BriefingEndBox: View {
    private let newCount: Int?
    private let action: () -> Void
    @ScaledMetric(relativeTo: .headline) private var minHeight: CGFloat = 64

    init(newCount: Int?, action: @escaping () -> Void) {
        self.newCount = newCount
        self.action = action
    }

    private var hasNew: Bool {
        (newCount ?? 0) > 0
    }

    private var title: String {
        if let n = newCount, n > 0 { return "오늘 처음 잡힌 기술 \(n)개" }
        return "지금 뜨는 기술 보기"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.m) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(Typo.rowMain)
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Typo.rowMain)
                        .foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.leading)
                    if hasNew {
                        Text("소식에서 보기")
                            .font(Typo.rowSub)
                            .foregroundStyle(Palette.ink2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}
