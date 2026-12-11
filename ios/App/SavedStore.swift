import SwiftUI

// 저장함(명세 D-5). 이 기기 UserDefaults에만 보관한다.
// 저장 형식 v2(saved-items-v2) = [SavedEntry]. 처음 실행 때 v1(saved-items-v1)을 읽어 옮기고, v1 키는 지우지 않는다.
// 옮기기에 실패하면(v1을 읽지 못하면) v2를 쓰지 않아서 다음 실행 때 다시 시도한다.

enum SavedKind: String, Codable {
    case feedItem, briefingItem
}

struct SavedEntry: Codable, Hashable, Identifiable {
    var id: String                     // 피드 = item.id(지난 설명은 explanation.id), 브리핑 = "briefing|<date>|<section>|<name>"
    var kind: SavedKind
    var item: TrendItem?
    var explanation: Explanation?
    var pick: BriefingPick?
    var note: BriefingNote?
    var briefingDate: String?
    var briefingSection: BriefingSection?
    var feedGeneratedAt: String?       // 저장할 때 지표 기준 시각(feed.generatedAt)
    var savedAt: Date
    var doneAt: Date?                  // [선택] 다 봤어요

    init(id: String, kind: SavedKind, item: TrendItem? = nil, explanation: Explanation? = nil,
         pick: BriefingPick? = nil, note: BriefingNote? = nil, briefingDate: String? = nil,
         briefingSection: BriefingSection? = nil, feedGeneratedAt: String? = nil,
         savedAt: Date, doneAt: Date? = nil) {
        self.id = id
        self.kind = kind
        self.item = item
        self.explanation = explanation
        self.pick = pick
        self.note = note
        self.briefingDate = briefingDate
        self.briefingSection = briefingSection
        self.feedGeneratedAt = feedGeneratedAt
        self.savedAt = savedAt
        self.doneAt = doneAt
    }
}

/// v1 저장 모양(옛 SavedItem). 옮기기에만 쓴다.
private struct LegacySavedItem: Codable {
    var item: TrendItem
    var explanation: Explanation?
    var savedAt: Date
}

@MainActor
final class Bookmarks: ObservableObject {
    @Published private(set) var entries: [SavedEntry] = []

    /// 저장 목록이 바뀐 뒤 부른다(AppModel이 아이패드 저장함 선택을 맞추는 데 씀).
    var didChange: (@MainActor () -> Void)?

    private static let key = "saved-items-v2"
    private static let legacyKey = "saved-items-v1"

    /// v2를 읽는다. v2가 없거나 읽지 못하면 v1을 옮긴다(v1은 지우지 않음).
    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Self.key),
           let list = try? JSONDecoder().decode([SavedEntry].self, from: data) {
            entries = list
            return
        }
        if let migrated = Self.migrateLegacy() {
            entries = migrated
            persist()
        }
    }

    func contains(id: String) -> Bool {
        entries.contains { $0.id == id }
    }

    /// id로 저장본을 찾는다(기술 카드가 .saved 경로를 그릴 때).
    func entry(id: String) -> SavedEntry? {
        entries.first { $0.id == id }
    }

    /// 저장 ↔ 저장 취소. 새로 저장하면 맨 앞에 둔다.
    func toggle(_ entry: SavedEntry) {
        if let i = entries.firstIndex(where: { $0.id == entry.id }) {
            entries.remove(at: i)
        } else {
            var fresh = entry
            fresh.doneAt = nil
            entries.insert(fresh, at: 0)
        }
        persist()
    }

    /// [선택] 다 봤어요 / 다시 볼래요
    func setDone(_ id: String, _ done: Bool) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].doneAt = done ? Date() : nil
        persist()
    }

    func delete(ids: Set<String>) {
        guard !ids.isEmpty else { return }
        entries.removeAll { ids.contains($0.id) }
        persist()
    }

    // MARK: 저장본 만들기 (순수 함수, 어디서나 부를 수 있음)

    /// 피드 항목 저장본. 설명은 넘긴 것 → 지금 받아 둔 설명 순서로 쓴다.
    nonisolated static func entry(item: TrendItem, ex: Explanation?, snapshot: Snapshot) -> SavedEntry {
        SavedEntry(id: item.id,
                   kind: .feedItem,
                   item: item,
                   explanation: ex ?? snapshot.explanation(item),
                   feedGeneratedAt: snapshot.feed?.generatedAt,
                   savedAt: Date())
    }

    /// 지난 설명(피드에 없는 설명) 저장본. item은 없다.
    nonisolated static func entry(past ex: Explanation) -> SavedEntry {
        SavedEntry(id: ex.id, kind: .feedItem, explanation: ex, savedAt: Date())
    }

    /// 브리핑 항목 저장본. 그 줄이 없으면 nil.
    nonisolated static func entry(briefing ref: BriefingRef, snapshot: Snapshot) -> SavedEntry? {
        guard let b = snapshot.briefing else { return nil }
        switch ref.section {
        case .tryNow:
            guard b.tryNow.indices.contains(ref.index) else { return nil }
            let pick = b.tryNow[ref.index]
            return SavedEntry(id: briefingID(date: b.date, section: ref.section, name: pick.name),
                              kind: .briefingItem, pick: pick,
                              briefingDate: b.date, briefingSection: ref.section, savedAt: Date())
        case .watch, .reference:
            let notes = ref.section == .watch ? b.watch : b.reference
            guard notes.indices.contains(ref.index) else { return nil }
            let note = notes[ref.index]
            return SavedEntry(id: briefingID(date: b.date, section: ref.section, name: note.name),
                              kind: .briefingItem, note: note,
                              briefingDate: b.date, briefingSection: ref.section, savedAt: Date())
        }
    }

    /// "briefing|<date>|<section>|<name>"
    nonisolated static func briefingID(date: String?, section: BriefingSection, name: String) -> String {
        "briefing|\(date ?? "")|\(section.rawValue)|\(name)"
    }

    // MARK: 보관

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        didChange?()
    }

    /// v1을 읽어 v2 모양으로. v1이 없거나 읽지 못하면 nil(다음 실행 때 다시 시도).
    private static func migrateLegacy() -> [SavedEntry]? {
        guard let data = UserDefaults.standard.data(forKey: legacyKey),
              let list = try? JSONDecoder().decode([LegacySavedItem].self, from: data) else { return nil }
        var seen = Set<String>()
        var result: [SavedEntry] = []
        for old in list where !seen.contains(old.item.id) {
            seen.insert(old.item.id)
            result.append(SavedEntry(id: old.item.id, kind: .feedItem, item: old.item,
                                     explanation: old.explanation, savedAt: old.savedAt))
        }
        return result
    }
}

// MARK: - 표시용 계산 (저장함 줄, 개편 v3)

extension SavedEntry {
    /// 브리핑 항목 저장본인지(출처 타일 대신 브리핑 표시)
    var isBriefingEntry: Bool {
        kind == .briefingItem
    }

    /// 출처 타일 키("github" …). 브리핑 항목·모르면 "".
    var sourceKey: String {
        if let item { return item.source }
        if let ex = explanation {
            if let source = Clean.text(ex.source) { return source }
            if let colon = ex.id.firstIndex(of: ":") { return String(ex.id[..<colon]) }
        }
        return ""
    }

    /// 굵은 이름 한 줄: 설명의 이름 → 짧은 이름. 브리핑은 항목 이름.
    var displayName: String {
        switch kind {
        case .briefingItem:
            return Clean.text(pick?.name) ?? Clean.text(note?.name) ?? id
        case .feedItem:
            if let item { return ItemText.name(item, explanation) }
            if let ex = explanation {
                if let name = Clean.text(ex.name) { return name }
                var rest = Substring(ex.id)
                if let colon = rest.firstIndex(of: ":") { rest = rest[rest.index(after: colon)...] }
                if let slash = rest.lastIndex(of: "/") { rest = rest[rest.index(after: slash)...] }
                return String(rest)
            }
            return id
        }
    }

    /// 한국어 한 줄(회색): 한 줄 설명 → 브리핑 요약. 이름과 같거나 없으면 nil.
    var displayLine: String? {
        let line: String?
        switch kind {
        case .briefingItem:
            line = Clean.text(pick?.summary) ?? Clean.oneLine(note?.text)
        case .feedItem:
            if let item {
                line = ItemText.main(item, explanation)
            } else {
                line = Clean.oneLine(explanation?.oneLine)
            }
        }
        guard let text = line, !text.isEmpty, text != displayName else { return nil }
        return text
    }

    /// 출처 이름("GitHub", "아침 브리핑 · 써 볼 것")
    var sourceLabel: String {
        switch kind {
        case .briefingItem:
            return ["아침 브리핑", briefingSection?.title].compactMap { $0 }.joined(separator: " · ")
        case .feedItem:
            let key = sourceKey
            guard !key.isEmpty else { return "" }
            return SourceStyle.label(key, publisher: item?.publisher)
        }
    }

    /// "12월 6일 저장"
    var savedOnText: String {
        TimeText.monthDay(TimeText.kstDay(savedAt)) + " 저장"
    }
}
