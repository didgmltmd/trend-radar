import SwiftUI

// 화면에 내는 글의 규칙(명세 D-0-1). 지어내지 않고, 걸러 내거나 자르기만 한다.

// MARK: - Clean

enum Clean {
    /// nil, 빈 글, 공백만, 문자열 "null", "·"만 있는 것은 없음. 앞뒤 공백은 지운다.
    static func text(_ s: String?) -> String? {
        guard let s else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if t.lowercased() == "null" { return nil }
        if t.allSatisfy({ $0 == "·" || $0.isWhitespace }) { return nil }
        return t
    }

    /// 소개 글. "Comments"와 제목과 같은 것은 없음, 끝의 " Discussion | Link"(Product Hunt)는 지운다.
    static func subtitle(_ item: TrendItem) -> String? {
        guard var s = text(item.subtitle) else { return nil }
        let tail = "Discussion | Link"
        if s.hasSuffix(tail) {
            guard let rest = text(String(s.dropLast(tail.count))) else { return nil }
            s = rest
        }
        if s == "Comments" { return nil }
        if s == item.title.trimmingCharacters(in: .whitespacesAndNewlines) { return nil }
        return s
    }

    /// 브리핑 메모. 앞뒤 "·"와 공백을 지우고, 전체가 괄호로 감싸였으면 괄호를 벗긴다.
    /// 예: "(HN 518점) ·" → "HN 518점", "·" → 없음
    static func note(_ s: String?) -> String? {
        guard let s else { return nil }
        let edge = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "·"))
        var t = s.trimmingCharacters(in: edge)
        if isWhollyWrapped(t) {
            t = String(t.dropFirst().dropLast()).trimmingCharacters(in: edge)
        }
        return text(t)
    }

    /// 끝의 "." 하나만 지운다("…"나 ".."로 끝나면 그대로 둔다).
    static func trimPeriod(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("."), !t.hasSuffix("..") {
            return String(t.dropLast())
        }
        return t
    }

    /// 첫 "("가 마지막 ")"에서 닫히는지.
    private static func isWhollyWrapped(_ t: String) -> Bool {
        guard t.count >= 2, t.first == "(", t.last == ")" else { return false }
        let chars = Array(t)
        var depth = 0
        for (i, c) in chars.enumerated() {
            if c == "(" {
                depth += 1
            } else if c == ")" {
                depth -= 1
                if depth == 0 && i < chars.count - 1 { return false }
                if depth < 0 { return false }
            }
        }
        return depth == 0
    }
}

// MARK: - 숫자·주소 도구(이 파일 안에서만)

private enum NumberText {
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

    /// 7273 → "7,273"
    static func grouped(_ n: Int) -> String {
        grouping.string(from: NSNumber(value: n)) ?? String(n)
    }

    /// 글에서 처음 나오는 숫자 토막(앞의 +/− 포함, 쉼표·소수점 유지). "오늘 +2,723(별 기호)" → "+2,723", "737점" → "737"
    static func firstNumber(in s: String) -> String? {
        let chars = Array(s)
        guard let start = chars.firstIndex(where: { $0.isASCII && $0.isNumber }) else { return nil }
        var end = start
        while end < chars.count, chars[end].isASCII && (chars[end].isNumber || chars[end] == "," || chars[end] == ".") {
            end += 1
        }
        let signs: [Character] = ["+", "-", "−"]
        var begin = start
        if begin > 0, signs.contains(chars[begin - 1]) { begin -= 1 }
        var token = String(chars[begin..<end])
        while let last = token.last, last == "," || last == "." { token.removeLast() }
        return token.isEmpty ? nil : token
    }
}

private enum URLBits {
    /// "www."를 뗀 호스트
    static func host(_ raw: String) -> String? {
        guard let host = URLComponents(string: raw)?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    static func pathParts(_ raw: String) -> [String] {
        guard let path = URLComponents(string: raw)?.path else { return [] }
        return path.split(separator: "/").map(String.init)
    }

    /// github.com/owner/repo/... → "owner/repo"
    static func githubRepo(_ raw: String) -> String? {
        guard host(raw) == "github.com" else { return nil }
        let parts = pathParts(raw)
        guard parts.count >= 2 else { return nil }
        return "\(parts[0])/\(parts[1])"
    }
}

// MARK: - ItemText

enum ItemText {
    /// 짧은 이름. github·hf는 `owner/` 뒤.
    static func title(_ item: TrendItem) -> String {
        if ["github", "hf-models"].contains(item.source), let slash = item.title.lastIndex(of: "/") {
            return String(item.title[item.title.index(after: slash)...])
        }
        return item.title
    }

    /// 한국어 설명이 있는지(oneLine이 비어 있지 않음).
    static func isExplained(_ ex: Explanation?) -> Bool {
        guard let ex else { return false }
        return Clean.text(ex.oneLine) != nil
    }

    /// 이름: 설명의 name, 없으면 짧은 이름.
    static func name(_ item: TrendItem, _ ex: Explanation?) -> String {
        Clean.text(ex?.name) ?? title(item)
    }

    /// 주인공 줄: 설명의 한 줄(끝 "." 하나 지움). 설명이 없으면 원문 제목(릴리스는 제목 + 버전).
    static func main(_ item: TrendItem, _ ex: Explanation?) -> String {
        if let ex, let one = Clean.text(ex.oneLine) {
            return Clean.trimPeriod(one)
        }
        let raw = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if item.source == "releases", let version = Clean.text(item.subtitle) ?? Clean.text(item.version),
           !raw.contains(version) {
            return raw.isEmpty ? version : "\(raw) \(version)"
        }
        return raw
    }

    /// 보조 줄(명세 D-0-1 표). 주인공·출처 이름과 같은 말이면 없음.
    static func secondary(_ item: TrendItem, _ ex: Explanation?) -> String? {
        let explained = isExplained(ex)
        let original = Clean.text(item.title)
        let candidate: String?
        switch item.source {
        case "github", "hf-models":
            candidate = explained ? original : Clean.subtitle(item)
        case "hackernews":
            if explained {
                candidate = original
            } else {
                let domain = Clean.subtitle(item)
                let comments = item.comments.map { "댓글 " + NumberText.grouped($0) }
                let joined = [domain, comments].compactMap { $0 }.joined(separator: " · ")
                candidate = joined.isEmpty ? nil : joined
            }
        case "papers":
            candidate = explained ? original : nil
        case "lobsters":
            candidate = explained ? original : URLBits.host(item.url)
        case "announcements":
            candidate = explained ? original : Clean.text(item.publisher)
        case "releases":
            candidate = URLBits.githubRepo(item.url) ?? releaseRepoFromID(item.id)
        default:   // geeknews, producthunt, 모르는 출처
            candidate = explained ? original : Clean.subtitle(item)
        }
        guard let text = Clean.text(candidate) else { return nil }
        if text == main(item, ex) { return nil }
        if text == SourceStyle.label(item.source, publisher: item.publisher) { return nil }
        return text
    }

    /// 원문 제목: 이름과 다르고 주인공 줄과도 다를 때만.
    static func originalTitle(_ item: TrendItem, _ ex: Explanation?) -> String? {
        guard let original = Clean.text(item.title) else { return nil }
        if original == name(item, ex) || original == main(item, ex) { return nil }
        return original
    }

    /// "releases:owner/repo" → "owner/repo"
    private static func releaseRepoFromID(_ id: String) -> String? {
        let prefix = "releases:"
        guard id.hasPrefix(prefix) else { return nil }
        let rest = String(id.dropFirst(prefix.count))
        return rest.contains("/") ? rest : nil
    }
}

// MARK: - MetricText

struct MetricParts: Hashable {
    var lead: String?
    var value: String
    var emphasized: Bool
    var text: String {
        if let lead { return "\(lead) \(value)" }
        return value
    }
}

struct StatCell: Hashable, Identifiable {
    var value: String
    var caption: String
    var emphasized: Bool
    var id: String { caption }
}

enum MetricText {
    /// 목록·위젯용 짧은 지표. value가 있고 metric이 비어 있지 않을 때만.
    /// github "오늘 +2,723(별 기호)" → 오늘 별 +2,723(강조), Hacker News "737점 · 댓글 279" → 737점, HF 모델 "좋아요 5,832" → 좋아요 5,832
    static func short(_ item: TrendItem) -> MetricParts? {
        guard let metric = usableMetric(item) else { return nil }
        let first = segments(metric).first ?? metric
        switch item.source {
        case "github":
            if first.hasPrefix("오늘"), let n = NumberText.firstNumber(in: first) {
                return MetricParts(lead: "오늘 별", value: n, emphasized: true)
            }
        case "hackernews":
            return MetricParts(lead: nil, value: starToWord(first), emphasized: false)
        default:
            break
        }
        if let space = first.firstIndex(of: " ") {
            let lead = String(first[..<space]).trimmingCharacters(in: .whitespaces)
            let rest = String(first[first.index(after: space)...]).trimmingCharacters(in: .whitespaces)
            if !lead.isEmpty, let c = rest.first, c.isNumber || c == "+" || c == "-" || c == "−" {
                return MetricParts(lead: lead, value: starToWord(rest), emphasized: false)
            }
        }
        return MetricParts(lead: nil, value: starToWord(first), emphasized: false)
    }

    /// 원문에서 별 기호(U+2605)만 " 별"로 바꾼 전체.
    static func full(_ item: TrendItem) -> String? {
        guard let metric = usableMetric(item) else { return nil }
        return starToWord(metric)
    }

    /// 카드 지표 칸(최대 3칸). 숫자는 원문 metric 글의 숫자를 쓴다. 상태 칸은 hot에 있는 항목만.
    static func stats(_ item: TrendItem, status: ItemStatus?) -> [StatCell] {
        let metric = usableMetric(item)
        let parts = metric.map(segments) ?? []
        let statusCell = status.map {
            StatCell(value: $0.text, caption: "지금 뜨는 목록에", emphasized: $0 == .newToday)
        }
        var cells: [StatCell] = []

        func segment(containing word: String) -> String? {
            parts.first(where: { $0.contains(word) })
        }

        switch item.source {
        case "github":
            if let first = parts.first, first.hasPrefix("오늘"), let n = NumberText.firstNumber(in: first) {
                cells.append(StatCell(value: n, caption: "오늘 늘어난 별", emphasized: true))
            }
            if let statusCell { cells.append(statusCell) }
            if let stars = item.stars {
                cells.append(StatCell(value: NumberText.grouped(stars), caption: "전체 별", emphasized: false))
            }
        case "hackernews":
            if let first = parts.first, first.contains("점"), let n = NumberText.firstNumber(in: first) {
                cells.append(StatCell(value: n, caption: "점수", emphasized: false))
            }
            if let seg = segment(containing: "댓글"), let n = NumberText.firstNumber(in: seg) {
                cells.append(StatCell(value: n, caption: "댓글", emphasized: false))
            } else if metric != nil, let c = item.comments {
                cells.append(StatCell(value: NumberText.grouped(c), caption: "댓글", emphasized: false))
            }
            if let statusCell { cells.append(statusCell) }
        case "hf-models":
            if let seg = segment(containing: "좋아요"), let n = NumberText.firstNumber(in: seg) {
                cells.append(StatCell(value: n, caption: "좋아요", emphasized: false))
            } else if let likes = item.likes {
                cells.append(StatCell(value: NumberText.grouped(likes), caption: "좋아요", emphasized: false))
            }
            if let downloads = item.downloads {
                cells.append(StatCell(value: NumberText.grouped(downloads), caption: "다운로드", emphasized: false))
            }
            if let statusCell { cells.append(statusCell) }
        case "papers":
            if let seg = segment(containing: "추천"), let n = NumberText.firstNumber(in: seg) {
                cells.append(StatCell(value: n, caption: "추천", emphasized: false))
            }
            if let statusCell { cells.append(statusCell) }
        default:
            if let first = parts.first {
                cells.append(StatCell(value: starToWord(first), caption: "", emphasized: false))
            }
            if let statusCell { cells.append(statusCell) }
        }
        return Array(cells.prefix(3))
    }

    /// value가 있고 metric이 비어 있지 않을 때만. GeekNews·Lobsters·PH·발표의 metric은 출처·사람 이름이라 value가 없다.
    private static func usableMetric(_ item: TrendItem) -> String? {
        guard item.value != nil else { return nil }
        return Clean.text(item.metric)
    }

    private static func segments(_ metric: String) -> [String] {
        metric.components(separatedBy: " · ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func starToWord(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "\u{2605}", with: " 별")   // 별 기호(U+2605)
        while t.contains("  ") { t = t.replacingOccurrences(of: "  ", with: " ") }
        return t.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - X 소식 줄

/// X 구간 줄의 글. 원문 전문은 앱에 없으므로 서버가 준 한국어 한 줄 요약·작성자·반응 수·시각만 쓴다(지어내지 않음).
enum XText {
    /// 요약이 없는 글(사진만 있는 글, 요약 실패)의 주인공 자리. "이 소식은 한국어 설명이 없어요"(D-7)와 같은 말투.
    static let noSummary = "이 글은 한국어 요약이 없어요"

    /// 주인공 줄: 한국어 한 줄 요약(끝의 "." 하나만 지움). 없으면 nil.
    static func summary(_ post: XPost) -> String? {
        guard let s = Clean.text(post.summary) else { return nil }
        return Clean.trimPeriod(s)
    }

    /// 보조 줄 앞부분: "작성자 이름 · @계정". 이름이 없거나 계정과 같으면 "@계정"만.
    static func author(_ post: XPost) -> String? {
        let bare = Clean.text(post.handle).map { $0.hasPrefix("@") ? String($0.dropFirst()) : $0 }
        let handle = Clean.text(bare).map { "@" + $0 }
        let name = Clean.text(post.authorName)
        switch (name, handle) {
        case let (name?, handle?):
            if name == handle || "@" + name == handle { return handle }
            return name + " · " + handle
        case let (name?, nil):
            return name
        case let (nil, handle?):
            return handle
        case (nil, nil):
            return nil
        }
    }

    /// 오른쪽 반응 수: "좋아요 1,234 · 리포스트 56". 숫자에 늘 낱말을 붙인다. 둘 다 없으면 nil.
    static func reactions(_ post: XPost) -> String? {
        var parts: [String] = []
        if let likes = post.likes { parts.append("좋아요 " + NumberText.grouped(likes)) }
        if let reposts = post.reposts { parts.append("리포스트 " + NumberText.grouped(reposts)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 정렬 기준 한 줄(D-2 ④): "X 리스트 · 지난 24시간 반응이 큰 순서". 하루 단위로 나뉘면 "지난 3일".
    static func criteria(_ feed: XFeed?) -> String {
        guard let hours = feed?.window?.hours, hours > 0 else { return "X 리스트 · 반응이 큰 순서" }
        let span = hours > 24 && hours % 24 == 0 ? "\(hours / 24)일" : "\(hours)시간"
        return "X 리스트 · 지난 \(span) 반응이 큰 순서"
    }
}

// MARK: - 상태

enum ItemStatus: Hashable {
    case newToday
    case streak(Int)

    /// "오늘 처음" / "4일째"
    var text: String {
        switch self {
        case .newToday: return "오늘 처음"
        case .streak(let days): return "\(days)일째"
        }
    }
}

enum StatusText {
    /// 같은 id가 hot에 있을 때만. isNew면 오늘 처음, streakDays ≥ 2면 N일째.
    static func of(_ item: TrendItem, hot: [TrendItem]) -> ItemStatus? {
        guard let hit = hot.first(where: { $0.id == item.id }) else { return nil }
        if hit.isNew == true { return .newToday }
        if let days = hit.streakDays, days >= 2 { return .streak(days) }
        return nil
    }
}

// MARK: - 브리핑 글

enum BriefingText {
    /// 첫 문장. 처음 나오는 "." 뒤가 공백이나 끝이면 거기까지. 점 바로 뒤가 공백이 아니면(v0.2.26 등) 건너뛴다.
    /// 나눌 곳이 없으면 전체. 괄호를 지우지 않고 문장을 고치지 않는다.
    static func lede(_ paragraph: String) -> String {
        let text = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cut = ledeEnd(text) else { return text }
        return String(text[..<cut])
    }

    /// 첫 문장 뒤의 나머지. 없으면 "".
    static func rest(_ paragraph: String) -> String {
        let text = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cut = ledeEnd(text) else { return "" }
        return String(text[cut...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 리드와 나머지를 한 AttributedString으로(Text + Text를 쓰지 않으려고).
    static func attributed(_ paragraph: String, lede ledeColor: Color, rest restColor: Color,
                           ledeFont: Font, restFont: Font) -> AttributedString {
        var result = AttributedString(lede(paragraph))
        result[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = ledeColor
        result[AttributeScopes.SwiftUIAttributes.FontAttribute.self] = ledeFont
        let tail = rest(paragraph)
        if !tail.isEmpty {
            var restPart = AttributedString(" " + tail)
            restPart[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = restColor
            restPart[AttributeScopes.SwiftUIAttributes.FontAttribute.self] = restFont
            result.append(restPart)
        }
        return result
    }

    /// 위젯 한 줄: 서버의 headlineShort가 있으면 그것, 없으면 첫 문장.
    static func widgetLine(_ briefing: Briefing, _ index: Int) -> String {
        if let shorts = briefing.headlineShort, shorts.indices.contains(index), let s = Clean.text(shorts[index]) {
            return s
        }
        guard briefing.headline.indices.contains(index) else { return "" }
        return lede(briefing.headline[index])
    }

    /// 첫 문장이 끝나는 곳(마침표 바로 뒤). 나눌 곳이 없거나 마침표가 글 끝이면 nil.
    private static func ledeEnd(_ text: String) -> String.Index? {
        var from = text.startIndex
        while from < text.endIndex, let dot = text[from...].firstIndex(of: ".") {
            let next = text.index(after: dot)
            if next == text.endIndex { return nil }
            if text[next].isWhitespace { return next }
            from = next
        }
        return nil
    }
}

// MARK: - 링크 이름

enum LinkText {
    /// 주소에서만 뽑은 이름.
    static func label(_ url: String) -> String {
        guard let host = URLBits.host(url) else { return url }
        let parts = URLBits.pathParts(url)
        switch host {
        case "github.com":
            guard parts.count >= 2 else { return "GitHub" }
            if parts.count >= 5, parts[2] == "releases", parts[3] == "tag" {
                return "릴리스 " + parts[4]
            }
            if parts.count >= 4, parts[2] == "releases", parts.contains("download"), let file = parts.last {
                return file
            }
            if parts.count >= 4, parts[2] == "commit" {
                return "커밋 " + String(parts[3].prefix(7))
            }
            return "GitHub · \(parts[0])/\(parts[1])"
        case "arxiv.org":
            if parts.count >= 2, ["abs", "pdf"].contains(parts[0]) {
                var paper = parts[1]
                if paper.hasSuffix(".pdf") { paper = String(paper.dropLast(4)) }
                return "arXiv " + paper
            }
            return host
        case "huggingface.co":
            if parts.count >= 3, ["datasets", "spaces"].contains(parts[0]) {
                return "Hugging Face · " + parts[2]
            }
            if parts.count >= 2 {
                return "Hugging Face · " + parts[1]
            }
            return host
        default:
            return host
        }
    }

    /// 같은 이름이 둘 이상이면 뒤에 경로 끝 토막을 붙여 구분한다.
    static func labels(_ urls: [String]) -> [String] {
        let base = urls.map { label($0) }
        var counts: [String: Int] = [:]
        for name in base { counts[name, default: 0] += 1 }
        var result: [String] = []
        for (i, name) in base.enumerated() {
            if (counts[name] ?? 0) > 1, let last = URLBits.pathParts(urls[i]).last, last != name {
                result.append("\(name) · \(last)")
            } else {
                result.append(name)
            }
        }
        return result
    }
}

// MARK: - 주제 추세

enum TopicTrend: Hashable {
    case up(Int), flat, down(Int), noHistory
}

enum TopicMath {
    /// 평소 = 평균을 반올림(0.5는 위로)
    static func usual(_ t: Topic) -> Int? {
        guard let average = t.average else { return nil }
        return Int(average.rounded())
    }

    /// 차이 = 오늘 − 평소. 기록이 하루뿐(change == nil)이면 nil.
    static func delta(_ t: Topic) -> Int? {
        guard t.change != nil, let usual = usual(t) else { return nil }
        return t.today - usual
    }

    static func trend(_ t: Topic) -> TopicTrend {
        guard let d = delta(t) else { return .noHistory }
        if d >= 1 { return .up(d) }
        if d == 0 { return .flat }
        return .down(-d)
    }

    /// 목록형: "평소보다 4건 많아요" / "평소와 비슷해요" / "평소보다 9건 적어요" / "오늘 처음 셌어요"
    static func sentence(_ t: Topic) -> String {
        switch trend(t) {
        case .up(let n): return "평소보다 \(n)건 많아요"
        case .flat: return "평소와 비슷해요"
        case .down(let n): return "평소보다 \(n)건 적어요"
        case .noHistory: return "오늘 처음 셌어요"
        }
    }

    /// 상세형: "평소 21건보다 4건 많아요" / "평소 12건과 비슷해요" / "평소 17건보다 9건 적어요" / "오늘 처음 셌어요"
    static func detailSentence(_ t: Topic) -> String {
        guard let usual = usual(t) else { return "오늘 처음 셌어요" }
        switch trend(t) {
        case .up(let n): return "평소 \(usual)건보다 \(n)건 많아요"
        case .flat: return "평소 \(usual)건과 비슷해요"
        case .down(let n): return "평소 \(usual)건보다 \(n)건 적어요"
        case .noHistory: return "오늘 처음 셌어요"
        }
    }

    /// 평소를 낼 때 쓴 앞선 날 수(= 기록 수 − 1)
    static func pastDays(_ t: Topic) -> Int {
        max(t.series.count - 1, 0)
    }
}
