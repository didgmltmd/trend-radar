import SwiftUI
import UIKit

// 브리핑 줄(개편 v3 명세 4장·I8)과 받는 중 자리.
// - BriefingHeroCard: 남색(brandNavy) 머리 카드. 레이더 원이 천천히 돌고(보일 때만), '오늘의 세 줄'(핵심 정리)이 차례로 떠오른다.
// - HeadlineItem: 머리 카드 안 한 줄(번호 동그라미 + 흰 굵은 줄, 누르면 펼침).
// - BriefRow: 써 볼 것·지켜볼 것·참고 목록 줄(출처 타일 40 + 이름 + 미리 보기).
// - BriefingReferenceRow: '참고할 것' 카드의 한 줄.
// 모든 줄은 좌우 여백(rowGutter: 카드 안 20, 흰 목록에서는 화면 여백)을 스스로 넣는다.
// 화면은 줄을 가장자리까지 붙여 두고 줄 사이에 Hairline().rowGutter()를 둔다.
// 글 줄은 lineLimit(n)으로 상한만 두고 자리를 예약하지 않는다(자연 높이).
// 받는 중 자리(스켈레톤)는 줄과 같은 파일에 둔다. 줄 모양을 바꾸면 스켈레톤도 같은 글자 스타일·줄 수·안쪽 여백으로 맞춘다.

// MARK: - 남색 머리 카드 (I8)

/// 브리핑 머리 카드: brandNavy 바탕(라이트·다크 같음), 모서리 20, 위 20. 오른쪽 위에 레이더 원(RadarScope)이 걸쳐 천천히 돈다.
/// 레이더는 LoopGate(보이는 탭·앱 앞·움직임 줄이기 꺼짐)에 더해 iOS 18에서는 스크롤로 화면 밖에 나가면 멈춘다.
/// 머리 = 위 줄(신호점 + eyebrow, onBrandAccent) + 제목(cardTitle 흰색). title이 nil이면(받는 중) 제목 자리에 회색 막대.
/// 안은 다크 색 체계로 그린다(누름 바탕·구분선·회색 막대가 남색 위에서 보이게).
struct BriefingHeroCard<Lines: View>: View {
    private let eyebrow: String
    private let title: String?
    private let lines: Lines
    private let spins: Bool
    @State private var onScreen = true

    /// spins: 레이더 부채꼴을 돌릴지(받는 중 자리는 false: 받는 중은 상태 줄이 말하고, 첫 실행의 일을 줄인다)
    init(eyebrow: String, title: String?, spins: Bool = true, @ViewBuilder lines: () -> Lines) {
        self.eyebrow = eyebrow
        self.title = title
        self.spins = spins
        self.lines = lines()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(spacing: 6) {
                    Blip(color: Palette.signal, size: 6)
                    Text(eyebrow)
                        .font(Typo.eyebrowStrong)
                        .foregroundStyle(Palette.onBrandAccent)
                        .lineLimit(1)
                }
                if let title {
                    Text(title)
                        .font(Typo.cardTitle)
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    SkeletonText(font: Typo.cardTitle, lines: 1, widths: [.fixed(140)])
                        .modifier(SkeletonPulse())
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, ACardMetrics.inset)
            .padding(.top, ACardMetrics.inset)
            .padding(.bottom, Space.xs)
            lines
        }
        .padding(.bottom, Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            ZStack(alignment: .topTrailing) {
                Palette.brandNavy
                RadarScope(size: 260, tint: Palette.onBrandAccent, ringOpacity: 0.22, sweepOpacity: 0.32,
                           spins: spins && onScreen)
                    .offset(x: 96, y: -104)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .environment(\.colorScheme, .dark)
        .environment(\.rowInset, ACardMetrics.inset)
        .scrollVisible($onScreen)
        .cardMargin()
    }
}

enum BriefingHeroText {
    /// "오늘의 세 줄" / "어제의 세 줄" / "핵심 정리"(그 앞 날짜이거나 날짜를 모를 때). 줄 수는 한~다섯까지 말로, 그 밖은 "핵심 정리".
    static func title(count: Int, day: BriefingDay) -> String {
        let words = ["한", "두", "세", "네", "다섯"]
        guard (1...words.count).contains(count) else { return "핵심 정리" }
        switch day {
        case .today: return "오늘의 \(words[count - 1]) 줄"
        case .yesterday: return "어제의 \(words[count - 1]) 줄"
        case .older, .unknown: return "핵심 정리"
        }
    }
}

// MARK: - HeadlineItem

/// 머리 카드 안 한 줄. index는 0부터(화면에는 index + 1).
/// 접힘: [번호 동그라미 26(onBrandAccent 16% 면 + numeral onBrandAccent) | 12 | 제목 rowMain 흰색 최대 2줄(AX 4줄) | 갈매기 흰 50%].
/// 제목 = BriefingText.widgetLine. 펼침: 제목 줄 제한을 풀고, 8 아래 번호 칸만큼 들여 문단을 문장마다 단락으로(body 흰 78%).
/// 제목이 첫 문장과 같으면 첫 문장은 뺀다. 줄 전체를 누르면 toggle(Motion.disclose), 꾹 누르면 "문단 복사". 위아래 12.
struct HeadlineItem: View {
    private let index: Int
    private let title: String
    private let paragraph: String
    private let isExpanded: Bool
    private let isHighlighted: Bool
    private let toggle: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var badge: CGFloat = 26

    /// 펼친 제목의 줄 수 상한(사실상 제한 없음). 같은 Text에 lineLimit 하나만 걸어 접힘 ↔ 펼침이 깜빡이지 않게 한다.
    private static let openLines = 100

    init(index: Int, title: String, paragraph: String, isExpanded: Bool, isHighlighted: Bool,
         toggle: @escaping () -> Void) {
        self.index = index
        self.title = title
        self.paragraph = paragraph
        self.isExpanded = isExpanded
        self.isHighlighted = isHighlighted
        self.toggle = toggle
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var collapsedLines: Int { large ? 4 : 2 }

    private var sentences: [String] {
        let all = BriefingText.sentences(paragraph)
        let head = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = all.first, first == head else { return all }
        return Array(all.dropFirst())
    }

    var body: some View {
        Button {
            withAnimation(reduceMotion ? Motion.fade : Motion.disclose) {
                toggle()
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    Text(String(index + 1))
                        .font(Typo.numeral)
                        .foregroundStyle(Palette.onBrandAccent)
                        .frame(width: badge, height: badge)
                        .background(Circle().fill(Palette.onBrandAccent.opacity(0.16)))
                    Text(title)
                        .font(Typo.rowMain)
                        .foregroundStyle(Color.white)
                        .lineLimit(isExpanded ? Self.openLines : collapsedLines)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !large {
                        Image(systemName: "chevron.down")
                            .font(Typo.meta.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.5))
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                }
                if isExpanded, !sentences.isEmpty {
                    SentenceStack(sentences, style: .paragraphs, tone: Color.white.opacity(0.78))
                        .padding(.top, Space.s)
                        .padding(.leading, badge + Space.m)
                        .transition(.opacity)
                }
            }
            .padding(.vertical, Space.m)
            .rowGutter()
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale(cornerRadius: Radius.tile, pressedTint: false))
        .navyHighlighted(isHighlighted)
        .contextMenu {
            Button {
                UIPasteboard.general.string = paragraph
            } label: {
                Label("문단 복사", systemImage: "doc.on.doc")
            }
        }
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(isExpanded ? "펼침" : "접힘")
        .accessibilityHint(isExpanded ? "접기" : "펼치기")
    }

    /// 접힘 "1번, <제목>", 펼침 "1번, <제목>, <문단>"
    private var accessibilityText: String {
        isExpanded ? "\(index + 1)번, \(title), \(paragraph)" : "\(index + 1)번, \(title)"
    }
}

// MARK: - BriefRow

/// 써 볼 것·지켜볼 것·참고 목록이 모두 같은 모양.
/// [출처 타일 40(SourceStyle 색) | 12 | 이름 rowMain 1줄(AX 2줄) / 2 아래 미리 보기 rowSub ink2 최대 2줄(AX 3줄) | 갈매기].
/// 위아래 12, 자연 높이. 타일은 source가 있을 때만 그린다(화면은 늘 넘긴다: BriefRow.source).
struct BriefRow: View {
    private let title: String
    private let preview: String
    private let source: String?
    private let trailingNote: String?
    private let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// trailingNote: 갈매기 앞의 작은 글(meta ink3). 없으면 갈매기만.
    init(title: String, preview: String, source: String? = nil, trailingNote: String? = nil, isSelected: Bool = false) {
        self.title = title
        self.preview = preview
        self.source = source
        self.trailingNote = trailingNote
        self.isSelected = isSelected
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            if let source {
                SourceTile(source: source)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.rowMain)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(large ? 2 : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !preview.isEmpty {
                    // 세로 자연 크기를 지킨다: 타일·갈매기와 한 줄(HStack)에 있으면 폭을 다투다 2줄 글이 1줄에서 잘리던 문제
                    Text(preview)
                        .font(Typo.rowSub)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(large ? 3 : 2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let trailingNote {
                Text(trailingNote)
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .lineLimit(1)
                    .fixedSize()
            }
            if !large {
                Image(systemName: "chevron.right")
                    .font(Typo.meta.weight(.semibold))
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Space.m)
        .rowGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                    .fill(Palette.accentSoft)
                    .padding(.horizontal, Space.s)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension BriefRow {
    /// 브리핑 줄의 출처 타일: 첫 링크의 출처 키. 아는 출처가 아니거나 링크가 없으면 "web".
    static func source(_ links: [String]) -> String {
        links.first.flatMap { LinkText.sourceKey($0) } ?? "web"
    }
}

// MARK: - 참고할 것 한 줄

/// '참고할 것' 카드의 줄 하나. [앞 세 항목의 출처 타일(32)을 6씩 겹쳐 놓은 묶음 | 12 | 이름을 " · "로 이은 글(rowSub ink, 최대 2줄(AX 3줄)) | 갈매기].
/// 위아래 12, 최소 높이 44. 개수는 카드 머리 오른쪽에만 둔다.
struct BriefingReferenceRow: View {
    private let names: [String]
    private let sources: [String]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(names: [String], sources: [String] = []) {
        self.names = names
        self.sources = sources
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var joined: String {
        names.joined(separator: " · ")
    }

    /// 겹쳐 놓을 타일(같은 출처는 한 번, 셋까지)
    private var stack: [String] {
        var seen: [String] = []
        for s in sources where !seen.contains(s) {
            seen.append(s)
            if seen.count == 3 { break }
        }
        return seen
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            if !stack.isEmpty, !large {
                // 6만 겹친다(타일 32의 가운데 기호는 가리지 않음). 타일마다 카드색 테두리 2로 앞뒤를 가른다.
                HStack(spacing: -6) {
                    ForEach(Array(stack.enumerated()), id: \.offset) { i, source in
                        SourceTile(source: source, size: 32)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(Palette.card, lineWidth: 2)
                                    .padding(-1)
                            }
                            .zIndex(Double(stack.count - i))
                    }
                }
                .accessibilityHidden(true)
            }
            Text(joined.isEmpty ? " " : joined)
                .font(Typo.rowSub)
                .foregroundStyle(Palette.ink)
                .lineLimit(large ? 3 : 2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !large {
                Image(systemName: "chevron.right")
                    .font(Typo.meta.weight(.semibold))
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Space.m)
        .frame(minHeight: 44)
        .rowGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(BriefingSection.reference.title) \(names.count)개, \(joined)")
    }
}

// MARK: - 스켈레톤

/// BriefRow 한 줄 자리: 타일 40 자리 + 12 + [rowMain 1줄 / 2 / rowSub 2줄(AX 3줄)], 위아래 12.
struct BriefRowSkeleton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    init() {}

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let side = 40 * min(scale, 1.5)
        HStack(alignment: .center, spacing: Space.m) {
            SkeletonBlock(width: side, height: side, radius: min(Radius.tile, side * 0.35))
            VStack(alignment: .leading, spacing: 2) {
                SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(0.5)])
                SkeletonText(font: Typo.rowSub, lines: large ? 3 : 2, widths: [.fraction(1), .fraction(0.7)])
            }
        }
        .padding(.vertical, Space.m)
        .rowGutter()
    }
}

/// 브리핑 탭 첫 받기 자리. 받은 화면과 같은 카드·간격이다:
/// [남색 머리 카드: 위 줄 + 제목 막대 + 3 × (번호 동그라미 자리 | 제목 rowMain 1줄)] → 16 → [카드: 머리 막대 + 3 × BriefRowSkeleton].
/// 맥박은 회색 막대에만 준다(남색 바탕·멈춘 레이더는 그대로).
struct BriefingSkeleton: View {
    @ScaledMetric(relativeTo: .headline) private var badge: CGFloat = 26

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: ACardMetrics.gap) {
            BriefingHeroCard(eyebrow: "아침 브리핑", title: nil, spins: false) {
                VStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { i in
                        if i > 0 { Hairline().rowGutter() }
                        HStack(alignment: .center, spacing: Space.m) {
                            Circle()
                                .fill(Palette.onBrandAccent.opacity(0.16))
                                .frame(width: badge, height: badge)
                            SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(0.7)])
                        }
                        .padding(.vertical, Space.m)
                        .rowGutter()
                    }
                }
                .modifier(SkeletonPulse())
            }
            ACard {
                VStack(alignment: .leading, spacing: 0) {
                    SkeletonText(font: Typo.sectionTitle, lines: 1, widths: [.fixed(90)])
                        .padding(.horizontal, ACardMetrics.inset)
                        .padding(.top, ACardMetrics.inset - Space.s)
                        .padding(.bottom, Space.xs)
                    ForEach(0..<3, id: \.self) { i in
                        if i > 0 { Hairline().rowGutter() }
                        BriefRowSkeleton()
                    }
                }
                .modifier(SkeletonPulse())
            }
        }
        .accessibilityHidden(true)
    }
}
