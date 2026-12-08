import SwiftUI

// 저장함 탭(명세 D-5). 상태 줄은 없다(받기와 무관). 앱에서 밀기는 저장함에만 있다.
// 오른쪽으로 밀기 = "다 봤어요"/"다시 볼래요", 왼쪽으로 밀기 = "삭제". 누르면 저장할 때 보관한 설명으로 기술 카드를 연다.

struct SavedView: View {
    @EnvironmentObject private var bookmarks: Bookmarks

    var body: some View {
        TabShell(tab: .saved, singleColumn: bookmarks.entries.isEmpty) {
            SavedListContent()
        }
    }
}

private struct SavedListContent: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.navOrigin) private var origin
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query = ""
    @State private var editMode: EditMode = .inactive
    @State private var picked = Set<String>()
    @State private var showsDone = false

    private var isEditing: Bool { editMode.isEditing }

    /// 편집 모드일 때만 여러 줄 고르기를 켠다(평소에는 줄을 누르면 카드가 열린다).
    private var selection: Binding<Set<String>>? {
        isEditing ? $picked : nil
    }

    private var gutter: CGFloat {
        sizeClass == .regular ? Space.padGutter : Space.gutter
    }

    private var editTitle: String {
        isEditing ? "완료" : "편집"
    }

    /// "다 본 것 5개"
    private var doneTitle: String {
        "다 본 것 \(done.count)개"
    }

    /// 제목 막대를 숨긴 아이패드(TabRootChrome)인지. 그때는 검색 칸과 편집·삭제 버튼을 목록 위 줄(inlineBar)에 둔다.
    private var inlineChrome: Bool {
        TabRootChrome.hidesBar(sizeClass)
    }

    var body: some View {
        VStack(spacing: 0) {
            if inlineChrome && !bookmarks.entries.isEmpty && (Features.search || Features.savedEditMode) {
                inlineBar
            }
            Group {
                if bookmarks.entries.isEmpty {
                    EmptyState(symbol: .system("bookmark"),
                               title: "저장한 기술이 없어요",
                               message: "기술 카드에서 저장을 누르면 여기에 모여요",
                               action: EmptyAction(title: "소식 보기", run: {
                                   model.goToNews(.hot, filter: .all)
                               }))
                } else if !trimmedQuery.isEmpty && toView.isEmpty && done.isEmpty {
                    EmptyState(title: "‘\(trimmedQuery)’ 검색 결과가 없어요")
                } else {
                    list
                }
            }
            .frame(maxHeight: .infinity)
        }
        .tabRootTitle("저장함")
        .toolbar {
            // 아이폰(막대가 보일 때): 오른쪽 편집/완료, 편집 중 왼쪽 삭제. 아이패드는 inlineBar가 같은 동작을 맡는다.
            ToolbarItem(placement: .topBarTrailing) {
                if !inlineChrome && Features.savedEditMode && !bookmarks.entries.isEmpty {
                    Button(editTitle, action: toggleEdit)
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                if !inlineChrome && isEditing {
                    Button("삭제", role: .destructive, action: deletePicked)
                        .disabled(picked.isEmpty)
                }
            }
        }
        .modifier(SavedSearchModifier(enabled: Features.search && !inlineChrome, text: $query))
        .onChange(of: bookmarks.entries) { _, entries in
            let ids = Set(entries.map { $0.id })
            picked = picked.intersection(ids)
            if entries.isEmpty {
                editMode = .inactive
            }
        }
    }

    // MARK: 동작(막대 버튼·inlineBar가 함께 쓴다)

    private func toggleEdit() {
        // 움직임 줄이기면 선택 원이 미끄러져 들어오지 않고 바로 바뀐다(C-6)
        withAnimation(reduceMotion ? nil : Animation.default) {
            if isEditing {
                editMode = .inactive
                picked = []
            } else {
                editMode = .active
            }
        }
    }

    private func deletePicked() {
        bookmarks.delete(ids: picked)
        picked = []
    }

    // MARK: 아이패드 위 줄

    /// 아이패드(제목 막대를 숨김): [검색 칸(목록 여백에 맞춤)] [삭제(편집 중)] [편집/완료]. 스크롤과 상관없이 목록 위에 고정한다
    /// (검색 결과가 없을 때도 검색어를 고칠 수 있게). 버튼은 막대 버튼처럼 글자만, 누르는 영역 최소 44.
    /// 큰 글씨(AX)에서는 버튼 글이 길어져 검색 칸이 눌려 사라지므로, 검색 칸을 한 줄 전체에 두고 버튼은 그 아래 줄 오른쪽에 둔다
    /// (해 보기 머리 줄과 같은 규칙: 큰 글씨면 세로로 쌓는다).
    private var inlineBar: some View {
        Group {
            if typeSize.isAccessibilitySize && Features.search {
                VStack(alignment: .trailing, spacing: Space.xs) {
                    SearchField(text: $query, prompt: SavedSearchModifier.prompt)
                    if isEditing || Features.savedEditMode {
                        HStack(spacing: Space.l) {
                            barButtons
                        }
                    }
                }
            } else {
                HStack(spacing: Space.l) {
                    if Features.search {
                        SearchField(text: $query, prompt: SavedSearchModifier.prompt)
                    } else {
                        Spacer(minLength: 0)
                    }
                    barButtons
                }
            }
        }
        .padding(.horizontal, gutter)
        .padding(.bottom, Space.s)
    }

    /// [삭제(편집 중)] [편집/완료]
    @ViewBuilder
    private var barButtons: some View {
        if isEditing {
            Button(role: .destructive, action: deletePicked) {
                barButtonLabel("삭제")
            }
            .buttonStyle(.borderless)
            .disabled(picked.isEmpty)
        }
        if Features.savedEditMode {
            Button(action: toggleEdit) {
                barButtonLabel(editTitle)
            }
            .buttonStyle(.borderless)
        }
    }

    /// 막대 버튼 같은 글자 버튼(색은 버튼 역할이 정함: 보통 accent, 삭제는 시스템 빨강). 누르는 영역 최소 44×44.
    private func barButtonLabel(_ title: String) -> some View {
        Text(title)
            .font(Typo.body)
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }

    // MARK: 목록

    private var list: some View {
        List(selection: selection) {
            if !toView.isEmpty {
                SectionHeader("볼 것")
                    .padding(.top, Space.s)
                    .padding(.bottom, Space.xs)
                    .padding(.horizontal, gutter)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Palette.canvas)
                    .selectionDisabled()
                let scope = PagingScope(label: "볼 것", ids: toView.map { $0.id })
                ForEach(toView) { entry in
                    row(entry, scope: scope, isDone: false)
                }
            }
            if Features.savedDone && !done.isEmpty {
                // 다 본 것: 기본은 접힘. 갈매기 180°(Motion.disclose)
                Button {
                    withAnimation(reduceMotion ? nil : Motion.disclose) {
                        showsDone.toggle()
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        // 큰 글씨(AX)에서는 개수가 잘리지 않게 줄을 바꾼다(SectionHeader와 같은 규칙)
                        Text(doneTitle)
                            .font(Typo.sectionTitle)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                            .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
                        Spacer(minLength: Space.s)
                        Image(systemName: "chevron.down")
                            .font(Typo.meta)
                            .foregroundStyle(Palette.ink3)
                            .rotationEffect(.degrees(showsDone ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                    .padding(.top, Space.l)
                    .padding(.bottom, Space.xs)
                    .padding(.horizontal, gutter)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.canvas)
                .selectionDisabled()
                .accessibilityValue(showsDone ? "펼침" : "접힘")
                if showsDone {
                    let scope = PagingScope(label: "다 본 것", ids: done.map { $0.id })
                    ForEach(done) { entry in
                        row(entry, scope: scope, isDone: true)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
    }

    @ViewBuilder
    private func row(_ entry: SavedEntry, scope: PagingScope, isDone: Bool) -> some View {
        let route = Route.saved(SavedRef(id: entry.id, scope: scope))
        let inset = gutter
        Group {
            if isEditing {
                SavedRow(entry: entry)
            } else {
                Button {
                    model.open(route, origin: origin)
                } label: {
                    SavedRow(entry: entry, isSelected: model.isSelected(route, in: .saved))
                }
                .buttonStyle(RowPressStyle())
            }
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Palette.canvas)
        .listRowSeparatorTint(Palette.hairline)
        .alignmentGuide(.listRowSeparatorLeading) { _ in inset }
        .alignmentGuide(.listRowSeparatorTrailing) { d in d.width - inset }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if Features.savedDone {
                if isDone {
                    Button {
                        bookmarks.setDone(entry.id, false)
                    } label: {
                        Label("다시 볼래요", systemImage: "arrow.uturn.backward")
                    }
                    .tint(Palette.accent)
                } else {
                    Button {
                        bookmarks.setDone(entry.id, true)
                    } label: {
                        Label("다 봤어요", systemImage: "checkmark")
                    }
                    .tint(Palette.accent)
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                bookmarks.delete(ids: [entry.id])
            } label: {
                Label("삭제", systemImage: "trash")
            }
        }
    }

    // MARK: 거르기·나누기

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 검색: 이름·한 줄 설명·무엇인가요·브리핑 이름과 글에서 대소문자 없이 찾는다.
    private func matches(_ entry: SavedEntry) -> Bool {
        let q = trimmedQuery
        guard !q.isEmpty else { return true }
        let fields: [String?] = [
            entry.item?.title,
            entry.explanation?.name,
            entry.explanation?.oneLine,
            entry.explanation?.what,
            entry.pick?.name,
            entry.pick?.summary,
            entry.note?.name,
            entry.note?.text,
        ]
        return fields.contains { field in
            guard let field else { return false }
            return field.localizedCaseInsensitiveContains(q)
        }
    }

    private var filtered: [SavedEntry] {
        bookmarks.entries.filter { matches($0) }
    }

    /// 볼 것: 저장 시각 최신순(다 본 것 기능을 끄면 모두)
    private var toView: [SavedEntry] {
        filtered
            .filter { !Features.savedDone || $0.doneAt == nil }
            .sorted { $0.savedAt > $1.savedAt }
    }

    /// 다 본 것: 다 본 시각 최신순
    private var done: [SavedEntry] {
        guard Features.savedDone else { return [] }
        return filtered
            .filter { $0.doneAt != nil }
            .sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }
}

/// [선택] 저장함 검색(Features.search로 켜고 끔).
/// 아이폰은 막대의 .searchable, 아이패드는 SavedListContent.inlineBar의 SearchField(같은 query·같은 거르기).
private struct SavedSearchModifier: ViewModifier {
    static let prompt = "저장한 것에서 찾기"

    let enabled: Bool
    @Binding var text: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $text, prompt: Self.prompt)
        } else {
            content
        }
    }
}
