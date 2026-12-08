import Foundation

// 기술 카드의 내용(명세 D-3, H-4). 화면 없이 값만 만든다(순수 함수 CardModel.make).
// 원문에 없는 숫자·문장을 만들지 않는다. 글은 Clean으로 걸러 내고 자르기만 하며, 화면 문구는 D-7 표에서 가져온다.

// MARK: - 카드에 들어오는 것

/// 브리핑 항목 하나(써 볼 것 = pick, 지켜볼 것·참고할 것 = note)
enum BriefingItem: Hashable {
    case pick(BriefingPick)
    case note(BriefingNote)

    var name: String {
        switch self {
        case .pick(let p): return p.name
        case .note(let n): return n.name
        }
    }

    var links: [String] {
        switch self {
        case .pick(let p): return p.links
        case .note(let n): return n.links
        }
    }
}

/// 기술 카드가 그릴 내용의 출처(AppModel.resolve·content가 만든다)
enum DetailContent: Hashable {
    case feed(TrendItem, Explanation?)
    case past(Explanation)
    case briefing(BriefingRef, BriefingItem, date: String?)
    case saved(SavedEntry)
}

// MARK: - 카드 조각

struct TopicChip: Hashable, Identifiable {
    var id: String
    var name: String
}

/// 누르면 AppModel.openURL로 여는 링크(앱 안 사파리, X 글 주소는 앱 안 X 글 화면). note는 이름 옆의 작은 글(토론 줄의 "댓글 279").
/// 위 지표 칸에 같은 댓글 수가 있으면 note를 비운다(한 화면에 같은 숫자를 두 번 두지 않음).
/// source는 관련 링크 칩의 출처 타일 키(LinkText.sourceKey). 아는 출처가 아니면 nil(화면이 "web"으로 그린다).
struct LinkItem: Hashable, Identifiable {
    var id: String { url }
    var label: String
    var url: String
    var note: String? = nil
    var source: String? = nil
}

/// 아래 띠의 주 버튼(원문 보기 / 릴리스 노트 보기 / 논문 보기 / X 글 보기)
struct PrimaryAction: Hashable {
    var title: String
    var url: String

    /// 주소가 X 글이면 이름을 "X 글 보기"로 바꾼다. 누르면 앱 안 X 글 화면(본문·기기 번역)으로 가므로 이름이 그것을 말한다
    /// (어디서 열지는 AppModel.openURL과 같은 규칙 LinkRouting).
    init(title: String, url: String) {
        self.title = LinkRouting.xStatusID(url) != nil ? Self.xTitle : title
        self.url = url
    }

    static let xTitle = LinkRouting.xPostTitle
}

/// 질문 칸 하나. title이 없으면 머리말 없는 본문(브리핑 지켜볼 것·참고할 것).
/// stamp는 칸 제목 오른쪽 작은 글(fine ink3). 반응 칸의 "오전 3:30 기준"처럼 위 지표와 다른 때의 숫자임을 밝힌다.
struct CardSection: Hashable, Identifiable {
    enum Body: Hashable {
        case text(String)                           // 1문장: 한 문단
        case sentences([String])                    // 2문장 이상: 문장마다 단락(점 없음)
        case list([String])                         // 원래 목록(어디에 쓰나요): 점 목록
        case code(String)                           // 명령만(한글 없음·줄바꿈·백틱만): 명령 칸
        case prose(String, commands: [String])      // 한국어 해 보기. commands = 백틱 토막(코드 글꼴, 복사·보내기는 이것만)
    }

    /// 한 카드 안에서 칸 제목은 겹치지 않는다. 머리말 없는 본문은 하나뿐이다.
    var id: String { title ?? "본문" }
    var title: String?
    var body: Body
    var stamp: String? = nil
}

// MARK: - CardModel

/// 기술 카드 한 장의 모든 값(D-3 ①~⑭, 아래 띠). 화면은 이 값만 보고 그린다.
struct CardModel: Hashable {
    var source: String                  // 출처 키("github" …). 브리핑 항목은 CardModel.briefingSource
    var sourceLine: String              // ① "GitHub · Niko1221" / "Hacker News · 52분 전" / "써 볼 것 · 12월 6일 아침 브리핑"
    var sourceSection: String?          // ① 맨 앞의 브리핑 구간 이름("써 볼 것"). 제목 막대가 같은 이름을 보이면 화면이 뺀다
    var name: String                    // ②
    var originalTitle: String?          // ③
    var deck: String?                   // ④ 한 줄 설명
    var noExplanation: Bool             // ④ 자리에 notice를 그린다
    var explainFailed: Bool             // ④ 자리에 "설명을 받지 못했어요" + 다시 받기
    var stats: [StatCell]               // ⑥
    var statsCaption: String?           // ⑥ 아래 "오전 9:13 기준" / "12월 6일 저장할 때 값이에요"
    var techLink: ItemRef?              // ⑤ 브리핑 항목 → 기술 카드
    var briefingMention: BriefingMention?   // ⑦ 피드 항목 → 브리핑
    var topics: [TopicChip]             // ⑧
    var sections: [CardSection]         // ⑩ ⑪
    var discussion: LinkItem?           // ⑫
    var related: [LinkItem]             // ⑬
    var basis: String?                  // ⑭
    var primary: PrimaryAction?         // 아래 띠 주 버튼
    var shareURL: URL?                  // 제목 막대 공유
    var saveEntry: SavedEntry?          // 아래 띠 저장
    var notice: String?                 // ④ 자리 안내 글(설명 없음·릴리스·못 찾음)

    /// 브리핑 항목 카드의 source 값(출처 타일 대신 브리핑 표시를 그린다)
    static let briefingSource = "briefing"

    init(source: String, sourceLine: String, name: String) {
        self.source = source
        self.sourceLine = sourceLine
        self.name = name
        sourceSection = nil
        originalTitle = nil
        deck = nil
        noExplanation = false
        explainFailed = false
        stats = []
        statsCaption = nil
        techLink = nil
        briefingMention = nil
        topics = []
        sections = []
        discussion = nil
        related = []
        basis = nil
        primary = nil
        shareURL = nil
        saveEntry = nil
        notice = nil
    }

    var isBriefing: Bool { source == Self.briefingSource }

    /// ① 출처 줄. 제목 막대가 이미 브리핑 구간 이름을 보이면(위·아래 넘기기 "써 볼 것 · 1/5") 그 이름을 뺀다
    /// ("써 볼 것 · 12월 8일 아침 브리핑" → "12월 8일 아침 브리핑"). titleLabel이 nil이거나 다른 이름이면 그대로.
    func sourceLine(titleLabel: String?) -> String {
        let line = self.sourceLine
        guard let section = sourceSection, let titleLabel, titleLabel == section else { return line }
        let prefix = section + " · "
        guard line.hasPrefix(prefix) else { return line }
        return String(line.dropFirst(prefix.count))
    }

    /// ⑤ "기술 설명 보기 · Strata"
    var techLinkTitle: String {
        guard let name = Clean.text(techLink?.title) else { return "기술 설명 보기" }
        return "기술 설명 보기 · " + name
    }

    /// ⑦ "12월 6일 아침 브리핑에 실렸어요"
    var briefingMentionTitle: String? {
        guard let mention = briefingMention else { return nil }
        guard let date = Clean.text(mention.date) else { return "아침 브리핑에 실렸어요" }
        return TimeText.monthDay(date) + " 아침 브리핑에 실렸어요"
    }

    /// ⑨ 아래 구역(질문 칸·토론·관련 링크·근거)이 하나라도 있는지
    var hasLowerBlocks: Bool {
        !sections.isEmpty || discussion != nil || !related.isEmpty || basis != nil
    }

    /// 반응 칸 제목(가독성 명세 3-4). 구간 이름 '지금 뜨는'과 같은 말이다.
    static let reactionTitle = "왜 지금 뜨나요"

    /// ⑫ 토론 줄을 바로 아래(위 12)에 붙일 질문 칸 id = 반응 칸. 반응 칸이 없으면 nil(질문 칸들 뒤 제자리).
    var discussionAnchor: String? {
        guard discussion != nil else { return nil }
        return sections.first { $0.title == Self.reactionTitle }?.id
    }

    // MARK: 만들기

    /// D-3 표 전부. now는 상대 시각·"오전 9:13 기준"에 쓴다.
    static func make(_ content: DetailContent, snapshot: Snapshot, now: Date) -> CardModel {
        switch content {
        case .feed(let item, let ex):
            return feedCard(item: item, ex: ex, snapshot: snapshot, now: now, saved: nil)
        case .past(let ex):
            return pastCard(ex, saved: nil)
        case .briefing(let ref, let item, let date):
            return briefingCard(section: ref.section, item: item, date: date, snapshot: snapshot, saved: nil)
        case .saved(let entry):
            return savedCard(entry, snapshot: snapshot, now: now)
        }
    }

    /// 딥링크로 온 항목을 끝내 찾지 못했을 때(D-3 '못 찾음'). url이 없으면 nil(빈 화면이 대신함).
    static func missing(_ ref: ItemRef) -> CardModel? {
        guard let raw = Clean.text(ref.url), let url = URL(string: raw) else { return nil }
        let source = Clean.text(ref.source) ?? ""
        var card = CardModel(source: source,
                             sourceLine: source.isEmpty ? "" : SourceStyle.label(source),
                             name: Clean.text(ref.title) ?? LinkText.label(raw))
        card.noExplanation = true
        card.notice = "지금 받아 둔 목록에서 빠진 소식이에요"
        card.primary = PrimaryAction(title: "원문 보기", url: raw)
        card.shareURL = url
        return card
    }

    // MARK: 종류별

    /// 피드 항목. saved가 있으면 저장본(지표는 지금 피드에 있으면 지금 값, 없으면 저장할 때 값).
    private static func feedCard(item: TrendItem, ex: Explanation?, snapshot: Snapshot, now: Date,
                                 saved: SavedEntry?) -> CardModel {
        let explained = ItemText.isExplained(ex)
        let isRelease = item.source == "releases"
        let status = snapshot.status(of: item)
        let name = (isRelease && !explained) ? releaseName(item) : ItemText.name(item, ex)
        // ① 출처 줄은 지표 칸을 채운 뒤 정한다(상태가 지표 칸에 있으면 출처 줄에서 뺀다)
        var card = CardModel(source: item.source, sourceLine: "", name: name)
        card.originalTitle = (isRelease && !explained) ? ItemText.secondary(item, ex) : ItemText.originalTitle(item, ex)

        // ⑥ 지표: 저장본은 지금 피드에 있으면 지금 값, 없으면 저장할 때 값
        if let saved {
            if let current = snapshot.findItem(id: item.id, url: item.url) {
                card.stats = MetricText.stats(current, status: snapshot.status(of: current))
                card.statsCaption = card.stats.isEmpty ? nil : feedClock(snapshot, now: now)
            } else {
                card.stats = MetricText.stats(item, status: nil)
                card.statsCaption = card.stats.isEmpty
                    ? nil
                    : TimeText.monthDay(TimeText.kstDay(saved.savedAt)) + " 저장할 때 값이에요"
            }
        } else {
            card.stats = MetricText.stats(item, status: status)
            card.statsCaption = card.stats.isEmpty ? nil : feedClock(snapshot, now: now)
        }
        // 한 화면에 같은 숫자를 두 번 두지 않는다: "4일째"가 지표 칸(지금 뜨는 목록에)에 있으면 출처 줄에서 뺀다.
        let statusInStats = status.map { s in card.stats.contains { $0.value == s.text } } ?? false
        card.sourceLine = sourceLine(item: item, status: status, statusInStats: statusInStats, now: now)

        // ⑩ 질문 칸. 지표 칸이 있으면 반응 칸 머리에 설명을 정리한 때("오전 3:30 기준")를 단다(지표 캡션과 같은 꼴).
        if explained, let ex {
            card.deck = ItemText.main(item, ex)
            card.sections = qaSections(ex, reactionStamp: card.stats.isEmpty ? nil : explainedClock(ex, now: now))
        } else {
            card.noExplanation = true
            if isRelease {
                card.notice = "릴리스 노트는 원문에서 볼 수 있어요"
            } else {
                card.notice = "이 소식은 한국어 설명이 없어요"
                card.explainFailed = snapshot.explainFailure != nil
            }
            if let intro = introduction(item) {
                card.sections = [CardSection(title: "원문 소개", body: .text(intro))]
            }
        }

        card.briefingMention = snapshot.briefingMention(url: item.url)
        card.topics = topicChips(item.topics, snapshot: snapshot)

        if let discuss = Clean.text(item.discussUrl) {
            // 지표 칸에 댓글 수가 있으면(Hacker News) 토론 줄에는 되풀이하지 않는다.
            let commentsInStats = card.stats.contains { $0.caption == "댓글" }
            card.discussion = LinkItem(label: discussionLabel(discuss, source: item.source) + " 토론",
                                       url: discuss,
                                       note: commentsInStats ? nil : item.comments.map { "댓글 " + DetailText.grouped($0) })
        }

        if explained, let ex {
            // 반응 칸 머리가 정리한 때("오전 3:30 기준")를 이미 보이면 근거 줄에서 시각을 되풀이하지 않는다.
            let stamped = card.sections.contains { $0.stamp != nil }
            card.basis = basisText(ex, withTime: !stamped)
        }

        if let url = Clean.text(item.url) {
            card.primary = PrimaryAction(title: primaryTitle(item.source), url: url)
            card.shareURL = URL(string: url)
        }
        card.saveEntry = saved ?? Bookmarks.entry(item: item, ex: ex, snapshot: snapshot)
        return card
    }

    /// 피드에 없는 지난 설명(검색·딥링크). ① "GitHub · 12월 4일 정리", ⑥ 없음.
    private static func pastCard(_ ex: Explanation, saved: SavedEntry?) -> CardModel {
        let source = explanationSource(ex)
        var line = source.isEmpty ? "" : SourceStyle.label(source)
        let on = explainedOn(ex.generatedAt)
        if let on {
            line = line.isEmpty ? on : line + " · " + on
        }
        var card = CardModel(source: source, sourceLine: line, name: Clean.text(ex.name) ?? shortName(fromID: ex.id))
        if let one = Clean.oneLine(ex.oneLine) {
            card.deck = one
        } else {
            card.noExplanation = true
            card.notice = "이 소식은 한국어 설명이 없어요"
        }
        card.sections = qaSections(ex, reactionStamp: nil)
        // 출처 줄이 "12월 4일 정리"를 보이면 근거 줄에서 날짜·시각을 되풀이하지 않는다.
        card.basis = basisText(ex, withTime: on == nil)
        if let url = Clean.text(ex.url) {
            card.primary = PrimaryAction(title: primaryTitle(source), url: url)
            card.shareURL = URL(string: url)
        }
        card.saveEntry = saved ?? Bookmarks.entry(past: ex)
        return card
    }

    /// 브리핑 항목. 써 볼 것 = ④ summary + 해 보기 → 무엇인가요 → 메모(바로 해 볼 것이 먼저),
    /// 지켜볼 것·참고할 것 = 머리말 없는 본문. 2문장 이상 글은 문장마다 단락(body).
    /// ① "써 볼 것 · 12월 6일 아침 브리핑"이 어느 브리핑에서 왔는지 말하므로 ⑭ 근거 줄은 두지 않는다(같은 날짜를 되풀이하지 않음).
    private static func briefingCard(section: BriefingSection, item: BriefingItem, date: String?,
                                     snapshot: Snapshot, saved: SavedEntry?) -> CardModel {
        let day = Clean.text(date)
        let dayText = day.map { TimeText.monthDay($0) + " 아침 브리핑" } ?? "아침 브리핑"
        var card = CardModel(source: briefingSource,
                             sourceLine: section.title + " · " + dayText,
                             name: item.name)
        card.sourceSection = section.title

        switch item {
        case .pick(let pick):
            card.deck = Clean.text(pick.summary)
            var sections: [CardSection] = []
            if let tryIt = Clean.text(pick.tryIt) {
                sections.append(CardSection(title: "해 보기", body: tryBody(tryIt)))
            }
            if let what = Clean.text(pick.what) {
                sections.append(CardSection(title: "무엇인가요", body: body(what)))
            }
            if let note = Clean.note(pick.note) {
                sections.append(CardSection(title: "메모", body: body(note)))
            }
            card.sections = sections
        case .note(let note):
            if let text = Clean.text(note.text) {
                card.sections = [CardSection(title: nil, body: body(text))]
            }
        }

        // 첫 링크는 아래 주 버튼, 나머지는 ⑬ 관련 링크(첫 링크는 목록에서 뺌). 칩의 출처 타일은 주소에서 고른다.
        let links = item.links.compactMap { Clean.text($0) }
        let labels = LinkText.labels(links)
        if let first = links.first {
            card.primary = PrimaryAction(title: "원문 보기", url: first)
            card.shareURL = URL(string: first)
        }
        card.related = zip(labels, links).dropFirst().map { pair in
            LinkItem(label: pair.0, url: pair.1, source: LinkText.sourceKey(pair.1))
        }

        card.techLink = techLink(for: links, snapshot: snapshot)

        if let saved {
            card.saveEntry = saved
        } else {
            var pick: BriefingPick?
            var note: BriefingNote?
            switch item {
            case .pick(let p): pick = p
            case .note(let n): note = n
            }
            card.saveEntry = SavedEntry(id: Bookmarks.briefingID(date: date, section: section, name: item.name),
                                        kind: .briefingItem,
                                        pick: pick,
                                        note: note,
                                        briefingDate: date,
                                        briefingSection: section,
                                        savedAt: Date())
        }
        return card
    }

    /// 저장본: 저장할 때 보관한 설명으로 그린다.
    private static func savedCard(_ entry: SavedEntry, snapshot: Snapshot, now: Date) -> CardModel {
        switch entry.kind {
        case .briefingItem:
            let briefingItem: BriefingItem?
            if let pick = entry.pick {
                briefingItem = BriefingItem.pick(pick)
            } else if let note = entry.note {
                briefingItem = BriefingItem.note(note)
            } else {
                briefingItem = nil
            }
            guard let item = briefingItem else { return fallbackCard(entry) }
            let section = entry.briefingSection ?? (entry.pick != nil ? .tryNow : .watch)
            return briefingCard(section: section, item: item, date: entry.briefingDate,
                                snapshot: snapshot, saved: entry)
        case .feedItem:
            if let item = entry.item {
                return feedCard(item: item, ex: entry.explanation ?? snapshot.explanation(item),
                                snapshot: snapshot, now: now, saved: entry)
            }
            if let ex = entry.explanation {
                return pastCard(ex, saved: entry)
            }
            return fallbackCard(entry)
        }
    }

    private static func fallbackCard(_ entry: SavedEntry) -> CardModel {
        var card = CardModel(source: "", sourceLine: "", name: entry.id)
        card.saveEntry = entry
        return card
    }

    // MARK: 도우미

    /// ① 출처 이름 (+ " · " + owner: github·hf) + " · " + 상태("오늘 처음"/"4일째") 또는 올라온 시각("52분 전").
    /// "GitHub · Niko1221 · 4일째". owner를 여기서 말하므로 ③ 원문 제목 "Niko1221/Strata"는 ItemText.originalTitle이 뺀다.
    /// 상태가 ⑥ 지표 칸(지금 뜨는 목록에)에 있으면(statusInStats) 상태도 시각도 붙이지 않는다: "GitHub · Niko1221".
    private static func sourceLine(item: TrendItem, status: ItemStatus?, statusInStats: Bool, now: Date) -> String {
        var label = SourceStyle.label(item.source, publisher: item.publisher)
        if let owner = ItemText.owner(item) {
            label += " · " + owner
        }
        if let status { return statusInStats ? label : label + " · " + status.text }
        let time = TimeText.relative(item.publishedAt ?? item.createdAt, now: now)
        return time.isEmpty ? label : label + " · " + time
    }

    /// 릴리스 이름 = title + 버전(subtitle, 없으면 version). "claude-code v2.1.337"
    private static func releaseName(_ item: TrendItem) -> String {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let version = Clean.text(item.subtitle) ?? Clean.text(item.version), !title.contains(version) else {
            return title
        }
        return title.isEmpty ? version : title + " " + version
    }

    /// "원문 소개" 칸(설명 없는 피드 항목). 소개 글이 아닌 subtitle(HN 도메인, HF 작업 종류, 릴리스 버전,
    /// Lobsters "Comments")은 쓰지 않는다.
    private static func introduction(_ item: TrendItem) -> String? {
        let notIntro: Set<String> = ["hackernews", "hf-models", "releases", "lobsters"]
        guard !notIntro.contains(item.source) else { return nil }
        return Clean.subtitle(item)
    }

    /// ⑩ 질문 칸(가독성 명세 3-4): 무엇인가요 → 어디에 쓰나요 → 왜 좋은가요 → 전보다 무엇이 나은가요 →
    /// 왜 지금 뜨나요 → 해 보기. 단락과 목록이 번갈아 나온다. 점 목록은 원래 목록인 어디에 쓰나요에만 쓴다.
    /// reactionStamp: 반응 칸 머리 오른쪽 "오전 3:30 기준"(지표 칸이 있을 때만, 없으면 nil).
    private static func qaSections(_ ex: Explanation, reactionStamp: String?) -> [CardSection] {
        var result: [CardSection] = []
        if let s = Clean.text(ex.what) {
            result.append(CardSection(title: "무엇인가요", body: body(s)))
        }
        let uses = (ex.useCases ?? []).compactMap { Clean.text($0) }
        if !uses.isEmpty {
            result.append(CardSection(title: "어디에 쓰나요", body: .list(uses)))
        }
        if let s = Clean.text(ex.whyGood) {
            result.append(CardSection(title: "왜 좋은가요", body: body(s)))
        }
        if let s = Clean.text(ex.vsBefore) {
            result.append(CardSection(title: "전보다 무엇이 나은가요", body: body(s)))
        }
        if let s = Clean.text(ex.whyHot) {
            result.append(CardSection(title: reactionTitle, body: body(s), stamp: reactionStamp))
        }
        if let s = Clean.text(ex.tryIt) {
            result.append(CardSection(title: "해 보기", body: tryBody(s)))
        }
        return result
    }

    /// 글 칸: 2문장 이상이면 문장마다 단락(.sentences), 아니면 한 문단(.text). 문장은 고치지 않고 나누기만 한다.
    private static func body(_ s: String) -> CardSection.Body {
        let sentences = BriefingText.sentences(s)
        return sentences.count >= 2 ? .sentences(sentences) : .text(s)
    }

    /// ⑪ 해 보기(가독성 명세 3-4, 4-3 백틱 규칙)
    ///   1. 백틱 명령이 있고 그 밖에 한글 문장이 있으면 .prose(원문, commands:) — 문장은 그대로, 백틱 토막만 코드 글꼴, 복사는 명령만
    ///   2. 백틱 명령만 있으면 .code(명령을 줄마다)
    ///   3. 백틱이 없으면: 한글 한 줄이면 .prose(원문, commands: []), 아니면(명령·줄바꿈) .code(원문)
    /// 백틱 없는 글에서 명령을 짐작해 뽑지 않는다.
    private static func tryBody(_ s: String) -> CardSection.Body {
        let commands = TryItText.commands(s)
        if !commands.isEmpty {
            if TryItText.hasProse(s) { return .prose(s, commands: commands) }
            return .code(commands.joined(separator: "\n"))
        }
        if DetailText.hasHangul(s) && !s.contains("\n") { return .prose(s, commands: []) }
        return .code(s)
    }

    /// ⑭ "README·Hacker News 댓글을 읽고 12월 6일 오후 11:30에 정리했어요." / "제목과 소개 글만 보고 정리했어요."
    /// 서버 basis의 출처 약어는 용어집 이름으로 읽는다(C-5: 약어 HN·PH를 쓰지 않음. "HN 댓글" → "Hacker News 댓글").
    /// 위 지표와 다른 때의 숫자라는 것은 반응 칸 머리의 "… 기준"이 밝힌다(여기서 되풀이하지 않음).
    /// withTime == false면(정리한 때를 반응 칸 머리나 ① 출처 줄이 이미 보임) 시각 없이 "README를 읽고 정리했어요."
    private static func basisText(_ ex: Explanation, withTime: Bool) -> String {
        let sources = (ex.basis ?? []).compactMap { Clean.text($0) }.map { DetailText.spellOutSource($0) }
        guard !sources.isEmpty else { return "제목과 소개 글만 보고 정리했어요." }
        let joined = sources.joined(separator: "·")
        let read = joined + DetailText.objectParticle(joined) + " 읽고"
        if withTime, let date = TimeText.date(ex.generatedAt) {
            return read + " " + DetailText.dateTime(date) + "에 정리했어요."
        }
        return read + " 정리했어요."
    }

    /// ⑥ 캡션 "오전 9:13 기준"(피드 모은 시각)
    private static func feedClock(_ snapshot: Snapshot, now: Date) -> String? {
        guard let generated = TimeText.date(snapshot.feed?.generatedAt) else { return nil }
        return TimeText.clock(generated, now: now) + " 기준"
    }

    /// 반응 칸 머리 "오전 3:30 기준" / "어제 오후 11:02 기준" / "12월 5일 기준"(설명 정리 시각, 지표 캡션과 같은 꼴)
    private static func explainedClock(_ ex: Explanation, now: Date) -> String? {
        guard let generated = TimeText.date(ex.generatedAt) else { return nil }
        return TimeText.clock(generated, now: now) + " 기준"
    }

    /// ⑧ 주제 id → feed.topics 이름(못 찾으면 뺌, 겹침 뺌)
    private static func topicChips(_ ids: [String]?, snapshot: Snapshot) -> [TopicChip] {
        var seen = Set<String>()
        var chips: [TopicChip] = []
        for id in ids ?? [] where !seen.contains(id) {
            seen.insert(id)
            if let name = snapshot.topicName(id) {
                chips.append(TopicChip(id: id, name: name))
            }
        }
        return chips
    }

    /// ⑤ 브리핑 링크가 피드 항목이나 설명의 주소와 같으면 그 기술 카드로
    private static func techLink(for links: [String], snapshot: Snapshot) -> ItemRef? {
        for link in links {
            if let hit = snapshot.findItem(id: nil, url: link) {
                return ItemRef(item: hit, ex: snapshot.explanation(hit))
            }
            if let ex = snapshot.explain?.items.values.first(where: { Clean.text($0.url) == link }) {
                return ItemRef(id: ex.id, url: ex.url, title: Clean.text(ex.name) ?? shortName(fromID: ex.id),
                               source: explanationSource(ex))
            }
        }
        return nil
    }

    /// ⑫ 토론 줄 이름: 토론 주소의 사이트 이름, 모르면 출처 이름
    private static func discussionLabel(_ url: String, source: String) -> String {
        let host = URL(string: url)?.host?.lowercased() ?? ""
        if host.hasSuffix("ycombinator.com") { return SourceStyle.label("hackernews") }
        if host.hasSuffix("lobste.rs") { return SourceStyle.label("lobsters") }
        if host.hasSuffix("hada.io") { return SourceStyle.label("geeknews") }
        return SourceStyle.label(source)
    }

    /// 주 버튼 이름: 릴리스 "릴리스 노트 보기", 논문 "논문 보기", 그 밖 "원문 보기". 주소가 X 글이면 PrimaryAction이 "X 글 보기"로 바꾼다.
    private static func primaryTitle(_ source: String) -> String {
        switch source {
        case "releases": return "릴리스 노트 보기"
        case "papers": return "논문 보기"
        default: return "원문 보기"
        }
    }

    /// 설명 generatedAt → "12월 4일 정리"
    private static func explainedOn(_ raw: String?) -> String? {
        guard let date = TimeText.date(raw) else { return nil }
        return TimeText.monthDay(TimeText.kstDay(date)) + " 정리"
    }

    /// 설명의 출처: source 필드, 없으면 id 앞부분("github:owner/repo" → "github")
    private static func explanationSource(_ ex: Explanation) -> String {
        if let source = Clean.text(ex.source) { return source }
        if let colon = ex.id.firstIndex(of: ":") { return String(ex.id[..<colon]) }
        return ""
    }

    /// 이름이 없을 때 id에서 짧은 이름("github:owner/repo" → "repo")
    private static func shortName(fromID id: String) -> String {
        var rest = Substring(id)
        if let colon = rest.firstIndex(of: ":") { rest = rest[rest.index(after: colon)...] }
        if let slash = rest.lastIndex(of: "/") { rest = rest[rest.index(after: slash)...] }
        return rest.isEmpty ? id : String(rest)
    }
}

// MARK: - 글 도구(이 파일 안에서만)

private enum DetailText {
    private static let grouping: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.groupingSize = 3
        f.maximumFractionDigits = 0
        return f
    }()

    /// 279 → "279", 1402 → "1,402"
    static func grouped(_ n: Int) -> String {
        grouping.string(from: NSNumber(value: n)) ?? String(n)
    }

    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "M월 d일 a h:mm"
        return f
    }()

    /// "12월 6일 오후 11:30"
    static func dateTime(_ d: Date) -> String {
        dateTimeFormatter.string(from: d)
    }

    /// 한글 음절·자모가 있는지
    static func hasHangul(_ s: String) -> Bool {
        let ranges: [ClosedRange<UInt32>] = [0xAC00...0xD7A3, 0x1100...0x11FF, 0x3130...0x318F]
        return s.unicodeScalars.contains { scalar in
            ranges.contains { $0.contains(scalar.value) }
        }
    }

    /// 근거 낱말 맨 앞의 출처 약어를 출처 이름(SourceStyle.label)으로 바꾼다. 뒤 낱말은 그대로 둔다.
    /// "HN 댓글" → "Hacker News 댓글", "README" → 그대로. 낱말 치환일 뿐 새 내용을 만들지 않는다.
    static func spellOutSource(_ word: String) -> String {
        let abbreviations: [String: String] = ["HN": "hackernews", "PH": "producthunt"]
        let parts = word.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let head = parts.first, let key = abbreviations[String(head)] else { return word }
        let name = SourceStyle.label(key)
        return parts.count > 1 ? name + " " + String(parts[1]) : name
    }

    /// 목적격 조사: 끝 글자가 한글이면 받침으로 을/를, 그 밖(README 등 영문)은 "를"
    static func objectParticle(_ word: String) -> String {
        guard let last = word.unicodeScalars.last else { return "를" }
        let v = last.value
        if (0xAC00...0xD7A3).contains(v) {
            return (v - 0xAC00) % 28 == 0 ? "를" : "을"
        }
        return "를"
    }
}
