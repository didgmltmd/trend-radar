import SwiftUI

// 기술 레이더의 디자인 토큰. 앱과 위젯이 같은 색·모양을 쓰도록 여기서만 정한다.
// 컨셉: 앱 아이콘의 밤하늘 남색 레이더. 브랜드 면(헤더 카드·위젯 배경)에만 남색을 쓰고,
// 나머지는 시스템 배경 위 흰 카드로 둬서 글이 잘 읽히게 한다.

enum Brand {
    static let deep = Color(red: 0.047, green: 0.078, blue: 0.188)    // #0C1430
    static let mid = Color(red: 0.086, green: 0.200, blue: 0.470)     // #163378
    static let glow = Color(red: 0.192, green: 0.510, blue: 0.965)    // #3182F6
    static let soft = Color(red: 0.62, green: 0.76, blue: 1.0)

    static var gradient: LinearGradient {
        LinearGradient(colors: [deep, mid], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension SourceStyle {
    /// 출처를 나타내는 색. 늘 아이콘·글자와 함께 쓴다(색만으로 뜻을 전하지 않는다).
    static func color(_ source: String) -> Color {
        switch source {
        case "github": return Color(red: 0.55, green: 0.58, blue: 0.64)
        case "hackernews": return Color(red: 1.0, green: 0.40, blue: 0.0)
        case "hf-models": return Color(red: 1.0, green: 0.74, blue: 0.0)
        case "papers": return Color(red: 0.58, green: 0.45, blue: 0.98)
        case "releases": return Color(red: 0.20, green: 0.78, blue: 0.45)
        case "geeknews": return Color(red: 0.13, green: 0.55, blue: 0.95)
        case "lobsters": return Color(red: 0.75, green: 0.15, blue: 0.15)
        case "producthunt": return Color(red: 0.85, green: 0.33, blue: 0.20)
        case "announcements": return Color(red: 0.0, green: 0.62, blue: 0.62)
        default: return .gray
        }
    }

    static func short(_ source: String) -> String {
        switch source {
        case "github": return "GitHub"
        case "hackernews": return "HN"
        case "hf-models": return "HF"
        case "papers": return "논문"
        case "releases": return "릴리스"
        case "geeknews": return "GeekNews"
        case "lobsters": return "Lobsters"
        case "producthunt": return "PH"
        case "announcements": return "발표"
        default: return source
        }
    }
}

/// 출처 아이콘을 둥근 네모에 담은 표시. size로 위젯·앱 어디서나 같은 모양.
struct SourceBadge: View {
    let source: String
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: SourceStyle.symbol(source))
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(SourceStyle.color(source).gradient,
                        in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityLabel(SourceStyle.label(source))
    }
}

/// 숫자 값 알약. 오늘 늘어난 스타·점수 같은 지표를 같은 모양으로.
struct MetricPill: View {
    let text: String
    var onDark = false

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .foregroundStyle(onDark ? Color.white : Color.primary.opacity(0.75))
            .background(onDark ? Color.white.opacity(0.14) : Color.primary.opacity(0.06), in: Capsule())
    }
}

enum MetricText {
    /// "오늘 +1,595★" → "+1,595★", "1,687점 · 댓글 883" → "1,687점" 처럼 위젯용으로 짧게
    static func compact(_ item: TrendItem) -> String {
        guard let m = item.metric, !m.isEmpty else { return "" }
        let first = m.components(separatedBy: " · ").first ?? m
        return first.replacingOccurrences(of: "오늘 ", with: "")
    }
}

/// 항목 이름을 위젯·앱에서 짧고 읽기 좋게: 저장소·모델은 이름을 크게, 소유자는 작게.
enum ItemText {
    static func title(_ item: TrendItem) -> String {
        if ["github", "hf-models"].contains(item.source), let slash = item.title.lastIndex(of: "/") {
            return String(item.title[item.title.index(after: slash)...])
        }
        return item.title
    }

    static func sub(_ item: TrendItem) -> String {
        if ["github", "hf-models"].contains(item.source), let slash = item.title.lastIndex(of: "/") {
            let owner = String(item.title[..<slash])
            if let d = item.subtitle, !d.isEmpty, item.source == "github" { return "\(owner) · \(d)" }
            return owner
        }
        if item.source == "hackernews" { return "Hacker News · \(item.subtitle ?? "")" }
        if item.source == "papers" { return "Hugging Face 논문" }
        if let p = item.publisher { return p }
        return item.subtitle ?? SourceStyle.label(item.source)
    }

    /// 한국어 한 줄 설명. 설명이 아직 없으면 원문 소개로.
    static func oneLine(_ item: TrendItem, _ snap: Snapshot) -> String {
        if let e = snap.explanation(item) { return e.oneLine }
        if item.source == "geeknews", let s = item.subtitle, !s.isEmpty { return s }
        return detail(item)
    }

    static func detail(_ item: TrendItem) -> String {
        if let d = item.subtitle, !d.isEmpty, item.source != "hackernews" { return d }
        return sub(item)
    }
}
