import SwiftUI
import UIKit

// 기술 레이더의 디자인 토큰(명세 C절). 앱과 위젯이 같은 값을 쓰도록 여기서만 정한다.
// 색은 코드 색이고 colorset을 늘리지 않는다. `Color`에 정적 색 상수를 더하지 않는다(에셋 심볼 생성과 충돌).

extension Color {
    /// 0xRRGGBB 형태의 sRGB 색.
    init(rgb: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension UIColor {
    /// 0xRRGGBB 형태의 sRGB 색.
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - 색

enum PaletteRole: CaseIterable {
    case canvas, surface, surfacePressed, ink, ink2, ink3, inkDisabled, hairline,
         accent, accentSoft, onAccent, warning,
         grouped, card, cardInset,           // 허브 화면(가독성 명세 2-1). 값은 위 역할의 hex를 다시 쓴다
         signal, raised                      // 개편 v3(명세 2장): 신호·급상승 / 떠 있는 면(탭바·세그먼트 고른 알약)
}

enum Palette {
    /// 역할마다 라이트·다크 값.
    private static func hex(_ role: PaletteRole) -> (light: UInt32, dark: UInt32) {
        switch role {
        case .canvas: return (0xFFFFFF, 0x0D1019)
        case .surface: return (0xF3F4F7, 0x171B26)
        case .surfacePressed: return (0xE9EBF0, 0x212634)
        case .ink: return (0x14161C, 0xECEEF3)
        case .ink2: return (0x4A505C, 0xB4BAC6)
        case .ink3: return (0x646B78, 0x8C93A1)
        case .inkDisabled: return (0x9AA0AB, 0x5E6573)
        case .hairline: return (0xE3E5EA, 0x272C38)
        case .accent: return (0x2E4BC9, 0x8DA2FF)
        case .accentSoft: return (0xEDF0FC, 0x1E2747)
        case .onAccent: return (0xFFFFFF, 0x0D1019)
        case .warning: return (0xA35200, 0xF2A44A)
        case .grouped: return (0xF3F4F7, 0x0D1019)     // 허브 화면 바탕 = surface(라이트) / canvas(다크)
        case .card: return (0xFFFFFF, 0x171B26)        // 허브 카드 바탕 = canvas(라이트) / surface(다크)
        case .cardInset: return (0xF3F4F7, 0x212634)   // 카드 안 회색 면(스켈레톤) = surface(라이트) / surfacePressed(다크)
        case .signal: return (0xE8590C, 0xFF8A3D)      // 신호점·급상승(개편 v3 명세 2장 값 그대로)
        case .raised: return (0xFFFFFF, 0x262C3B)      // 떠 있는 면. 다크에서 card(171B26)보다 한 단계 밝아 바탕과 갈린다
        }
    }

    /// 색 체계를 직접 넘긴다. 위젯은 늘 이것을 쓴다.
    static func color(_ role: PaletteRole, _ scheme: ColorScheme) -> Color {
        let pair = hex(role)
        return Color(rgb: scheme == .dark ? pair.dark : pair.light)
    }

    /// 라이트·다크를 저절로 따르는 색. 앱 전용.
    static func dynamic(_ role: PaletteRole) -> Color {
        let pair = hex(role)
        return Color(uiColor: UIColor(dynamicProvider: { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? pair.dark : pair.light)
        }))
    }

    static var canvas: Color { dynamic(.canvas) }
    static var surface: Color { dynamic(.surface) }
    static var surfacePressed: Color { dynamic(.surfacePressed) }
    static var ink: Color { dynamic(.ink) }
    static var ink2: Color { dynamic(.ink2) }
    static var ink3: Color { dynamic(.ink3) }
    static var inkDisabled: Color { dynamic(.inkDisabled) }
    static var hairline: Color { dynamic(.hairline) }
    static var accent: Color { dynamic(.accent) }
    static var accentSoft: Color { dynamic(.accentSoft) }
    static var onAccent: Color { dynamic(.onAccent) }
    static var warning: Color { dynamic(.warning) }
    /// 허브 화면(브리핑·추세·주제 상세) 바탕. 카드(card)와 명암비 1.10(라이트·다크).
    static var grouped: Color { dynamic(.grouped) }
    /// 허브 화면의 흰 묶음(SectionCard) 바탕. 그림자·테두리 없음.
    static var card: Color { dynamic(.card) }
    /// 카드 안 회색 면(SkeletonBlock). 다크에서 card(171B26) 위에 surface를 칠하면 사라지므로 한 단계 밝다.
    static var cardInset: Color { dynamic(.cardInset) }
    /// 신호·급상승(블립·'지금 뜨는'·새 것 점). 포인트 색(accent)과 따로 쓴다.
    static var signal: Color { dynamic(.signal) }
    /// 떠 있는 면(알약 탭바·세그먼트의 고른 알약). 그림자(Elevation)와 함께 쓴다.
    static var raised: Color { dynamic(.raised) }

    /// 고정색(라이트·다크 같음)
    static let brandNavy = Color(rgb: 0x101A3C)
    static let onBrandAccent = Color(rgb: 0x8DA2FF)
    static let onBrandWarning = Color(rgb: 0xF2A44A)
}

// MARK: - 글자 (모두 Dynamic Type 글자 스타일)

enum Typo {
    // 앱
    static let sectionTitle: Font = .title3.bold()
    static let cardTitle: Font = .title2.bold()
    static let deck: Font = .title3
    // 숫자 3단(단위·앞 낱말은 늘 meta 또는 fine + ink3): figure 28 화면 대표 숫자 하나 / stat 20 칸·줄 오른쪽 큰 숫자 /
    // numeral 17 목록 머리 지표·핵심 정리 번호
    static let figure: Font = .system(.title, design: .rounded, weight: .bold).monospacedDigit()
    static let stat: Font = .system(.title3, design: .rounded, weight: .bold).monospacedDigit()
    static let numeral: Font = .system(.headline, design: .rounded, weight: .bold).monospacedDigit()
    static let rowMain: Font = .headline
    static let body: Font = .body
    static let bodyLede: Font = .body.weight(.semibold)
    static let rowSub: Font = .subheadline
    static let qaLabel: Font = .subheadline.weight(.semibold)
    static let eyebrow: Font = .footnote
    static let eyebrowStrong: Font = .footnote.weight(.semibold)
    static let meta: Font = .footnote.monospacedDigit()
    static let fine: Font = .caption
    static let code: Font = .system(.callout, design: .monospaced)

    // 위젯
    static let wHeader: Font = .caption.weight(.semibold)
    static let wTime: Font = .caption2.monospacedDigit()
    static let wEyebrow: Font = .caption2.weight(.semibold)
    static let wMain: Font = .footnote.weight(.medium)
    static let wLede: Font = .subheadline.weight(.semibold)
    static let wFeatureName: Font = .title3.weight(.bold)
    static let wSlotBody: Font = .footnote

    // 개편 v3 뼈대(명세 1장)
    /// 탭 뿌리 큰 제목 28pt 굵게
    static let headerTitle: Font = .title.bold()
    /// 접힌 머리의 작은 제목 17pt
    static let headerInline: Font = .headline
    /// 알약 탭바 이름
    static let tabLabel: Font = .caption2.weight(.semibold)
}

// MARK: - 간격·모서리

enum Space {
    static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16
    static let gutter: CGFloat = 20, padGutter: CGFloat = 24, xl: CGFloat = 24, xxl: CGFloat = 32
    static let readable: CGFloat = 680
}

enum Radius {
    static let s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16
    /// 개편 v3(명세 2장): 카드 20, 작은 면(출처 타일·도구 버튼 바탕·눌림 바탕) 14. 칩·알약은 Capsule(완전 둥금).
    static let card: CGFloat = 20, tile: CGFloat = 14
}

// MARK: - 그림자 (떠 있는 것에만: 탭바·떠 있는 버튼·몰입 카드)

/// 그림자 한 단계. 라이트는 남색 기운의 옅은 그림자, 다크는 검정을 더 진하게(바탕이 어두워 옅으면 안 보인다).
struct ShadowToken {
    let lightOpacity: Double
    let darkOpacity: Double
    let radius: CGFloat
    let y: CGFloat

    var color: Color {
        let light = lightOpacity, dark = darkOpacity
        return Color(uiColor: UIColor(dynamicProvider: { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(rgb: 0x000000, alpha: CGFloat(dark))
                : UIColor(rgb: 0x101A3C, alpha: CGFloat(light))
        }))
    }
}

enum Elevation {
    /// 떠 있는 알약 탭바·떠 있는 아래 띠·몰입 카드
    static let float = ShadowToken(lightOpacity: 0.12, darkOpacity: 0.55, radius: 18, y: 6)
    /// 그 위에 잠깐 뜨는 작은 것(날아가는 북마크·"새 소식 N개" 알약)
    static let raised = ShadowToken(lightOpacity: 0.10, darkOpacity: 0.45, radius: 8, y: 2)
}

extension View {
    /// 그림자 토큰을 건다. 떠 있는 것에만 쓴다(명세 2장).
    func elevation(_ token: ShadowToken) -> some View {
        shadow(color: token.color, radius: token.radius, x: 0, y: token.y)
    }
}

// MARK: - 움직임 (모두 움직임 줄이기를 지킨다)

enum Motion {
    /// 누름. 움직임 줄이기면 크기 변화 없이 바탕·불투명도만 짧게 바뀐다.
    static func press(reduce: Bool) -> Animation {
        reduce ? .easeOut(duration: 0.12) : .spring(response: 0.3, dampingFraction: 0.8)
    }

    static let select: Animation = .snappy(duration: 0.28)
    static let swap: Animation = .easeInOut(duration: 0.2)

    /// 처음 데이터가 그려질 때 줄마다 0.03초씩(8줄까지) 늦게. 움직임 줄이기면 한꺼번에 0.2초.
    static func appear(index: Int, reduce: Bool) -> Animation {
        if reduce { return .easeOut(duration: 0.2) }
        let step = Double(min(max(index, 0), 8))
        return .easeOut(duration: 0.28).delay(0.03 * step)
    }

    static let disclose: Animation = .easeInOut(duration: 0.25)
    static let highlightSeconds: Double = 1.2

    // 개편 v3(명세 3장). 움직임 줄이기면 모두 fade(짧은 페이드)로 바꾼다.
    /// 움직임 줄이기 대체: 짧은 페이드
    static let fade: Animation = .easeOut(duration: 0.18)
    /// 미끄러지는 강조(탭바 캡슐·알약 세그먼트)·탭바 숨김
    static let slide: Animation = .spring(response: 0.36, dampingFraction: 0.82)
    /// 머리 접힘·펼침
    static let collapse: Animation = .easeOut(duration: 0.18)
    /// I1 차례로 떠오름: 0.035초 간격, 8줄까지
    static let staggerStep: Double = 0.035
    static let staggerLimit = 8

    static func stagger(index: Int, reduce: Bool) -> Animation {
        if reduce { return fade }
        let step = Double(min(max(index, 0), staggerLimit))
        return .spring(response: 0.42, dampingFraction: 0.86).delay(staggerStep * step)
    }

    /// 스파크라인이 그려지는 시간
    static let drawSeconds: Double = 0.7
    /// 저장 북마크가 탭바로 날아가는 시간
    static let flightSeconds: Double = 0.62
    /// 레이더 부채꼴 한 바퀴(천천히)
    static let sweepPeriod: Double = 4.0
    /// 레이더 핑 한 번 퍼짐
    static let pingPeriod: Double = 1.6
    /// 블립 맥박 한 번
    static let pulsePeriod: Double = 1.4
}

// MARK: - 위젯 kind·기능 스위치

enum WidgetKinds {
    static let hot = "HotWidget", fresh = "FreshWidget", briefing = "BriefingWidget"
}

enum Features {                    // [선택] 항목 스위치. false면 그 기능만 사라지고 나머지는 그대로
    static let search = true
    static let seenDivider = true
    static let savedDone = true
    static let savedEditMode = true
    static let briefingBadge = true
    static let circularWidget = true
    // FreshWidget은 스위치가 아니라 TrendWidgetBundle의 한 줄로 켜고 끕니다(WidgetBundleBuilder 제약)
}
