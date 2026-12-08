import SwiftUI
import UIKit

// 브리핑 줄(가독성 명세 3-1: HeadlineItem·BriefRow·BriefingReferenceRow)과 받는 중 자리(BriefingSkeleton·BriefRowSkeleton).
// 모든 줄은 좌우 여백(screenGutter)을 스스로 넣고, 고른 줄·누른 줄 바탕은 모서리 12·좌우 8 들임이다.
// 브리핑 탭에서는 줄이 SectionCard 안에 있어 screenGutter가 카드 안 들임(16)이 된다. 참고 목록(흰 바탕)에서는 화면 여백이다.
// 화면은 줄을 가장자리까지 붙여 두고 줄 사이에 Hairline().screenGutter()를 둔다.
// 글 줄은 lineLimit(n)으로 상한만 두고 자리를 예약하지 않는다(자연 높이). 한 줄짜리 제목·미리 보기 아래에 빈 줄이
// 생기지 않아 줄 안의 글이 붙어 있고, 줄마다 위아래 안쪽 여백(12)은 같다.
// 받는 중 자리(스켈레톤)는 줄과 같은 파일에 둔다. 줄 모양을 바꾸면 스켈레톤도 같은 글자 스타일·줄 수·안쪽 여백으로 맞춘다.

// MARK: - BriefRow

/// 써 볼 것·지켜볼 것·참고 목록이 모두 같은 모양(가독성 명세 3-1).
/// 첫 줄 = [출처 타일 18 | 6 | 이름 rowMain 1줄], 4 아래 미리 보기 rowSub ink2 최대 2줄(AX 3줄, 타일 아래 왼쪽 끝부터,
/// 비었으면 그리지 않음), 오른쪽 갈매기. 위아래 안쪽 12. 높이는 자연 높이(줄을 예약하지 않음).
/// 타일은 source가 있을 때만 그린다(화면은 늘 넘긴다: BriefRow.source).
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
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .center, spacing: 6) {
                    if let source {
                        SourceMark(source: source, size: 18)
                    }
                    Text(title)
                        .font(Typo.rowMain)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !preview.isEmpty {
                    Text(preview)
                        .font(Typo.rowSub)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(large ? 3 : 2)
                        .multilineTextAlignment(.leading)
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
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Space.m)
        .screenGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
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
    /// 같은 역할의 줄(써 볼 것·지켜볼 것·참고 목록)이 모두 이 규칙을 써서 타일이 늘 있고 이름 시작점이 같다.
    static func source(_ links: [String]) -> String {
        links.first.flatMap { LinkText.sourceKey($0) } ?? "web"
    }
}

// MARK: - 참고할 것 한 줄

/// 브리핑 탭 '참고할 것' 카드의 줄 하나(가독성 명세 3-1). 이름을 " · "로 이은 글(rowSub ink, 최대 2줄(AX 3줄),
/// 자연 높이, 넘치면 끝에서 자름) + 갈매기. 위아래 12, 최소 높이 44(누르는 자리). 개수는 카드 머리 오른쪽에만 둔다(줄에서 다시 말하지 않음).
struct BriefingReferenceRow: View {
    private let names: [String]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(names: [String]) {
        self.names = names
    }

    private var large: Bool { typeSize.isAccessibilitySize }

    private var joined: String {
        names.joined(separator: " · ")
    }

    /// "참고할 것 5개, <이은 이름>"
    private var accessibilityText: String {
        "\(BriefingSection.reference.title) \(names.count)개, \(joined)"
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            Text(joined.isEmpty ? " " : joined)
                .font(Typo.rowSub)
                .foregroundStyle(Palette.ink)
                .lineLimit(large ? 3 : 2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !large {
                Image(systemName: "chevron.right")
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink3)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Space.m)
        .frame(minHeight: 44)
        .screenGutter()
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

// MARK: - HeadlineItem

/// 브리핑 핵심 정리 한 줄(가독성 명세 3-1). index는 0부터(화면에는 index + 1).
/// 접힘: [번호 numeral accent 폭 20 | 8 | 제목 rowMain ink 최대 2줄(AX 4줄), 자연 높이(짧은 제목은 한 줄) | 갈매기].
/// 제목 = BriefingText.widgetLine (headlineShort, 없으면 첫 문장). 펼침: 제목의 줄 제한을 풀고(긴 첫 문장도 끝까지 보임), 8 아래에 번호 칸만큼 들여
/// 문단을 문장마다 단락으로(SentenceStack .paragraphs, body ink2, 사이 12). 제목이 첫 문장과 같으면 첫 문장은 뺀다.
/// 줄 전체를 누르면 toggle(Motion.disclose로 감쌈), 꾹 누르면 "문단 복사". 위아래 안쪽 12.
struct HeadlineItem: View {
    private let index: Int
    private let title: String
    private let paragraph: String
    private let isExpanded: Bool
    private let isHighlighted: Bool
    private let toggle: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var numberWidth: CGFloat = 20

    /// 펼친 제목의 줄 수 상한(사실상 제한 없음). 같은 Text에 lineLimit(_:) 하나만 걸어
    /// 접힘 ↔ 펼침이 한 뷰의 줄 수 변화로 이어지게 한다(뷰를 갈아 끼우면 제목이 깜빡인다).
    /// 접힘도 자리를 예약하지 않으므로 상한 안에 들어가는 제목은 접힘·펼침 높이가 같고, 넘치는 제목만 펼칠 때 늘어난다.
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

    /// 펼침 단락: 문단을 문장마다 나눈 것. 제목이 첫 문장과 같으면(headlineShort가 없는 옛 브리핑) 첫 문장은 뺀다.
    private var sentences: [String] {
        let all = BriefingText.sentences(paragraph)
        let head = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = all.first, first == head else { return all }
        return Array(all.dropFirst())
    }

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.disclose) {
                toggle()
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Text(String(index + 1))
                        .font(Typo.numeral)
                        .foregroundStyle(Palette.accent)
                        .frame(width: numberWidth, alignment: .leading)
                    Text(title)
                        .font(Typo.rowMain)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(isExpanded ? Self.openLines : collapsedLines)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !large {
                        Image(systemName: "chevron.down")
                            .font(Typo.meta)
                            .foregroundStyle(Palette.ink3)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                }
                if isExpanded, !sentences.isEmpty {
                    SentenceStack(sentences, style: .paragraphs, tone: Palette.ink2)
                        .padding(.top, Space.s)
                        .padding(.leading, numberWidth + Space.s)
                }
            }
            .padding(.vertical, Space.m)
            .screenGutter()
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .highlighted(isHighlighted)
        .contextMenu {
            Button {
                UIPasteboard.general.string = paragraph
            } label: {
                Label("문단 복사", systemImage: "doc.on.doc")
            }
        }
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(stateText)
        .accessibilityHint(actionText)
    }

    /// 누르면 하는 일(D-10 동작 "펼치기"). 펼친 줄은 다시 누르면 접힌다.
    private var actionText: String {
        isExpanded ? "접기" : "펼치기"
    }

    /// 접힘 "1번, <제목>", 펼침 "1번, <제목>, <문단>"
    private var accessibilityText: String {
        isExpanded ? "\(index + 1)번, \(title), \(paragraph)" : "\(index + 1)번, \(title)"
    }

    /// 접힘 / 펼침
    private var stateText: String {
        isExpanded ? "펼침" : "접힘"
    }
}

// MARK: - 스켈레톤

/// BriefRow 한 줄 자리(가독성 명세 2-3): 첫 줄 18pt 타일 자리 + 6 + rowMain 1줄, 4 아래 rowSub 2줄(AX 3줄), 위아래 12.
/// BriefRow와 같은 글자 스타일·안쪽 여백이고, 줄 수는 BriefRow의 상한(미리 보기가 상한까지 찬 흔한 모양)이다.
/// BriefRow는 자연 높이라 미리 보기가 짧으면 받은 뒤 조금 낮아진다(갈매기는 높이에 닿지 않아 그리지 않는다).
struct BriefRowSkeleton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var markSide: CGFloat = 18

    init() {}

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .center, spacing: 6) {
                SkeletonBlock(width: markSide, height: markSide, radius: markSide * 0.28)
                SkeletonText(font: Typo.rowMain, lines: 1, widths: [.fraction(0.5)])
            }
            SkeletonText(font: Typo.rowSub, lines: large ? 3 : 2, widths: [.fraction(1), .fraction(0.7)])
        }
        .padding(.vertical, Space.m)
        .screenGutter()
    }
}

/// 브리핑 탭 첫 받기 자리(가독성 명세 2-3). 날짜 줄은 StatusLine이 맡고, 그 아래 12에서
/// [핵심 정리 카드: 머리(기호 자리 + sectionTitle 1줄, 폭 100) + 3 × (번호 numeral 1줄 폭 20 | 8 | 제목 rowMain 2줄(AX 4줄) = 접힌 제목의 상한, 위아래 12)]
/// → 12 → [써 볼 것 카드: 머리(기호 자리 + 폭 80) + 3 × BriefRowSkeleton]. 받은 화면(BriefingView)과 같은 카드·간격이다.
struct BriefingSkeleton: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var numberWidth: CGFloat = 20

    init() {}

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionCard {
                SkeletonCardHeader(width: 100, symbol: true)
                ForEach(0..<3, id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    HStack(alignment: .top, spacing: Space.s) {
                        SkeletonText(font: Typo.numeral, lines: 1, widths: [.fraction(0.8)])
                            .frame(width: numberWidth)
                        SkeletonText(font: Typo.rowMain, lines: large ? 4 : 2, widths: [.fraction(1), .fraction(0.6)])
                    }
                    .padding(.vertical, Space.m)
                    .screenGutter()
                }
            }
            SectionCard {
                SkeletonCardHeader(width: 80, symbol: true)
                ForEach(0..<3, id: \.self) { i in
                    if i > 0 { Hairline().screenGutter() }
                    BriefRowSkeleton()
                }
            }
        }
        .padding(.top, Space.m)
    }
}
