import SwiftUI

// 저장함 탭(명세 D-5, 개편 v3 I11·I14). 상태 줄은 없다(받기와 무관). 앱에서 밀기는 저장함에만 있다.
// 오른쪽으로 밀기 = "다 봤어요"/"다시 볼래요", 왼쪽으로 밀기 = "삭제"(줄이 옆으로 빠지며 접힘). 누르면 저장할 때 보관한 설명으로 기술 카드를 연다
// (iOS 18: 줄에서 카드가 커지며 열림, C_Zoom). 줄 오른쪽 체크를 누르면 체크가 그려지고 줄이 흐려진 뒤 '다 본 것'으로 옮겨 간다.

struct SavedView: View {
    @EnvironmentObject private var bookmarks: Bookmarks

    var body: some View {
        TabShell(tab: .saved, singleColumn: bookmarks.entries.isEmpty) {
            SavedListContent()
        }
        // 줌 전환 네임스페이스(합칠 때 TabShell 안으로 옮기면 이 줄은 지운다)
        .zoomNamespaceRoot()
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
    /// 체크를 눌러 '다 본 것'으로 옮겨 가는 중인 줄(체크가 그려지고 흐려지는 동안 '볼 것'에 남는다)
    @State private var finishing = Set<String>()
    @State private var doneTick = 0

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

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if bookmarks.entries.isEmpty {
                    // 목록이 없으면 큰 탭 이름을 빈 화면 위에 둔다(스크롤 머리, 개편 v3)
                    VStack(spacing: 0) {
                        ScrollHeaderTitle()
                        SavedEmptyView {
                            model.goToNews(.hot, filter: .all)
                        }
                        .frame(maxHeight: .infinity)
                    }
                } else if !trimmedQuery.isEmpty && toView.isEmpty && done.isEmpty {
                    VStack(spacing: 0) {
                        ScrollHeaderTitle()
                        EmptyState(title: "‘\(trimmedQuery)’ 검색 결과가 없어요")
                            .frame(maxHeight: .infinity)
                    }
                } else {
                    list
                }
            }
            .frame(maxHeight: .infinity)
        }
        // 검색은 머리의 돋보기, 편집·완료·삭제는 머리 오른쪽 글자 도구(아이폰·아이패드 같음)
        .tabRootTitle("저장함",
                      search: Features.search && !bookmarks.entries.isEmpty ? $query : nil,
                      searchPrompt: SavedSearch.prompt) {
            if isEditing {
                HeaderTextButton("삭제", role: .destructive, action: deletePicked)
                    .disabled(picked.isEmpty)
            }
            if Features.savedEditMode && !bookmarks.entries.isEmpty {
                HeaderTextButton(editTitle, action: toggleEdit)
            }
        }
        .onChange(of: bookmarks.entries) { _, entries in
            let ids = Set(entries.map { $0.id })
            picked = picked.intersection(ids)
            finishing = finishing.intersection(ids)
            if entries.isEmpty {
                editMode = .inactive
            }
        }
        .haptic(.success, trigger: doneTick)
    }

    // MARK: 동작(머리 도구 버튼)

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
        withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
            bookmarks.delete(ids: picked)
            picked = []
        }
    }

    /// 저장 해제(밀기·메뉴): 줄이 옆으로 빠지며 접힌다(목록의 지우기 애니메이션).
    private func remove(_ id: String) {
        withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
            bookmarks.delete(ids: [id])
        }
    }

    /// 체크: 볼 것 → 체크가 그려지고 흐려진 뒤(0.6초) 다 본 것으로 옮긴다. 다 본 것 → 바로 볼 것으로.
    private func toggleDone(_ entry: SavedEntry) {
        if entry.doneAt != nil {
            withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
                bookmarks.setDone(entry.id, false)
            }
            return
        }
        guard !finishing.contains(entry.id) else { return }
        finishing.insert(entry.id)
        doneTick += 1
        let id = entry.id
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: reduceMotion ? 250_000_000 : 650_000_000)
            withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
                bookmarks.setDone(id, true)
                finishing.remove(id)
            }
        }
    }

    // MARK: 목록

    private var list: some View {
        List(selection: selection) {
            // 큰 탭 이름(스크롤 머리, 개편 v3)
            ScrollHeaderTitle()
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.canvas)
                .selectionDisabled()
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
                ForEach(Array(toView.enumerated()), id: \.element.id) { i, entry in
                    row(entry, scope: scope, isDone: false, index: i)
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
                    ForEach(Array(done.enumerated()), id: \.element.id) { i, entry in
                        row(entry, scope: scope, isDone: true, index: i)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
    }

    @ViewBuilder
    private func row(_ entry: SavedEntry, scope: PagingScope, isDone: Bool, index: Int) -> some View {
        let route = Route.saved(SavedRef(id: entry.id, scope: scope))
        let inset = gutter
        let doneAction: (() -> Void)? = Features.savedDone ? { toggleDone(entry) } : nil
        SavedEntryRow(entry: entry,
                      done: isDone || finishing.contains(entry.id),
                      isSelected: !isEditing && model.isSelected(route, in: .saved),
                      editing: isEditing,
                      open: { model.open(route, origin: origin) },
                      toggleDone: doneAction)
            .zoomSource(id: route.zoomID)
            .staggerIn(index)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Palette.canvas)
        .listRowSeparatorTint(Palette.hairline)
        .alignmentGuide(.listRowSeparatorLeading) { _ in inset }
        .alignmentGuide(.listRowSeparatorTrailing) { d in d.width - inset }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if Features.savedDone {
                if isDone {
                    Button {
                        toggleDone(entry)
                    } label: {
                        Label("다시 볼래요", systemImage: "arrow.uturn.backward")
                    }
                    .tint(Palette.accent)
                } else {
                    Button {
                        toggleDone(entry)
                    } label: {
                        Label("다 봤어요", systemImage: "checkmark")
                    }
                    .tint(Palette.accent)
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                remove(entry.id)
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

/// [선택] 저장함 검색(Features.search로 켜고 끔). 검색 칸은 tabRootTitle(search:)이 머리 아래에 둔다.
private enum SavedSearch {
    static let prompt = "저장한 것에서 찾기"
}
