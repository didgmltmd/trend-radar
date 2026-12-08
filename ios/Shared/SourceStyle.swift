import SwiftUI
import WidgetKit

// 출처의 이름·기호·색(명세 C-5). 색은 늘 이름 글자 옆에만 쓴다(색만으로 뜻을 전하지 않는다).
// 약어(HN·PH·HF·발표)와 브랜드 로고를 흉내 내는 글자 기호는 쓰지 않는다.
// X(소식 탭 X 구간)는 피드 출처가 아니라 all에 넣지 않는다(출처 상태 시트에 나오지 않음). 기호는 로고 대신 말풍선.
// "web"(아는 출처가 아닌 웹 주소, 브리핑 줄·관련 링크 칩)도 피드 출처가 아니라 all에 넣지 않는다. 색은 기본(ink3).

enum SourceStyle {
    /// 표시 순서 9개
    static let all: [String] = [
        "github", "hackernews", "hf-models", "papers", "releases",
        "geeknews", "lobsters", "producthunt", "announcements",
    ]

    /// 출처 이름. 공식 발표는 발행처(publisher)가 있으면 그것을 쓴다.
    static func label(_ source: String, publisher: String? = nil) -> String {
        switch source {
        case "github": return "GitHub"
        case "hackernews": return "Hacker News"
        case "hf-models": return "HF 모델"
        case "papers": return "논문"
        case "releases": return "릴리스"
        case "geeknews": return "GeekNews"
        case "lobsters": return "Lobsters"
        case "producthunt": return "Product Hunt"
        case "announcements": return Clean.text(publisher) ?? "공식 발표"
        case "x": return "X"
        case "web": return "웹"
        default: return source
        }
    }

    static func symbol(_ source: String) -> String {
        switch source {
        case "github": return "chevron.left.forwardslash.chevron.right"
        case "hackernews": return "arrowtriangle.up.fill"
        case "hf-models": return "cube.fill"
        case "papers": return "doc.text.fill"
        case "releases": return "shippingbox.fill"
        case "geeknews": return "newspaper.fill"
        case "lobsters": return "bubble.left.and.bubble.right.fill"
        case "producthunt": return "bag.fill"
        case "announcements": return "megaphone.fill"
        case "x": return "quote.bubble.fill"
        case "web": return "link"
        default: return "circle.fill"
        }
    }

    /// 출처색. 위젯 남색 바탕 위에서는 다크 값을 쓴다.
    static func color(_ source: String, _ scheme: ColorScheme) -> Color {
        let pair = hex(source)
        return Color(rgb: scheme == .dark ? pair.dark : pair.light)
    }

    private static func hex(_ source: String) -> (light: UInt32, dark: UInt32) {
        switch source {
        case "github": return (0x5E6672, 0xA4ADB8)
        case "hackernews": return (0xC2570C, 0xFF9B57)
        case "hf-models": return (0xA87B00, 0xE8BE45)
        case "papers": return (0x6A4FD1, 0xA898FF)
        case "releases": return (0x1E8255, 0x5BCF95)
        case "geeknews": return (0x2A72AD, 0x6DB4EC)
        case "lobsters": return (0xA2352F, 0xF08079)
        case "producthunt": return (0xB4432A, 0xFF8C6B)
        case "announcements": return (0x0E7676, 0x4CCFC3)
        // 대비(C-5 계산법): 라이트 바탕 6.0 / 다크 바탕 7.9 / 남색 7.1, 옅은 면 위 라이트 5.0 / 다크 5.9
        case "x": return (0xB0306E, 0xF283B8)
        default: return (0x646B78, 0x8C93A1)   // ink3
        }
    }
}

/// 위젯용 출처 기호. 면 없이 기호만. fullColor가 아니면(틴트·잠금 화면) `.secondary`.
struct SourceGlyph: View {
    private let source: String
    private let font: Font
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme

    init(source: String, font: Font = Typo.wEyebrow) {
        self.source = source
        self.font = font
    }

    var body: some View {
        Image(systemName: SourceStyle.symbol(source))
            .font(font)
            .foregroundStyle(style)
            .accessibilityLabel(SourceStyle.label(source))
    }

    private var style: AnyShapeStyle {
        if renderingMode == .fullColor {
            return AnyShapeStyle(SourceStyle.color(source, colorScheme))
        }
        return AnyShapeStyle(HierarchicalShapeStyle.secondary)
    }
}

/// 앱용 출처 표시. 출처색 옅은 면(라이트 12%, 다크 18%) 위에 출처색 기호. 글자 크기를 따라 커진다.
struct SourceMark: View {
    private let source: String
    private let size: CGFloat
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    @Environment(\.colorScheme) private var colorScheme

    init(source: String, size: CGFloat = 18) {
        self.source = source
        self.size = size
    }

    var body: some View {
        let side = size * scale
        let tint = SourceStyle.color(source, colorScheme)
        Image(systemName: SourceStyle.symbol(source))
            .resizable()
            .scaledToFit()
            .frame(width: side * 0.55, height: side * 0.55)
            .foregroundStyle(tint)
            .frame(width: side, height: side)
            .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.12),
                        in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
            .accessibilityLabel(SourceStyle.label(source))
    }
}
