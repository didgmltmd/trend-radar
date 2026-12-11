import SwiftUI

// 저장함 줄과 빈 화면(개편 v3 명세 I11·I14). 소식 줄과 같은 결: 출처 타일 + 굵은 이름 한 줄 + 한국어 한 줄(회색) + 작은 출처·저장 날짜.
// 오른쪽 '다 봤어요' 체크: 누르면 원이 차오르고 체크가 그려지며(trim) 줄이 흐려진다. 움직임 줄이기면 짧은 페이드.

// MARK: - 줄

/// 저장함 줄 하나. 줄 전체(체크 칸 빼고)를 누르면 open, 체크를 누르면 toggleDone.
/// - done: 보이는 상태(체크가 그려짐·줄이 흐려짐). 화면이 '다 봤어요'로 옮기기 전 잠깐도 true다.
/// - toggleDone: nil이면 체크 칸을 그리지 않는다(기능 꺼짐·편집 중).
/// - editing: 편집 모드(목록의 고르기 원이 왼쪽에 생김). 누름·체크를 끈다.
struct SavedEntryRow: View {
    let entry: SavedEntry
    let done: Bool
    let isSelected: Bool
    let editing: Bool
    let open: () -> Void
    let toggleDone: (() -> Void)?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var tileSize: CGFloat = 40

    private var gutter: CGFloat {
        sizeClass == .regular ? Space.padGutter : Space.gutter
    }

    private var showsCheck: Bool {
        toggleDone != nil && !editing
    }

    var body: some View {
        HStack(spacing: 0) {
            if editing {
                content
                    .padding(.leading, gutter)
                    .padding(.trailing, gutter)
            } else {
                Button(action: open) {
                    content
                        .padding(.leading, gutter)
                        .padding(.trailing, showsCheck ? Space.xs : gutter)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                                    .fill(Palette.accentSoft)
                                    .padding(.leading, Space.s)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScale(scale: 0.98, cornerRadius: Radius.tile))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenLabel)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            if showsCheck, let toggleDone {
                DoneCheck(done: done, action: toggleDone)
                    .padding(.trailing, gutter - 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var content: some View {
        HStack(alignment: .center, spacing: Space.m) {
            tile
                .opacity(done ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.displayName)
                    .font(Typo.rowMain)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                if let line = entry.displayLine {
                    Text(line)
                        .font(Typo.rowSub)
                        .foregroundStyle(Palette.ink2)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                        .multilineTextAlignment(.leading)
                }
                Text(metaLine)
                    .font(Typo.fine)
                    .foregroundStyle(Palette.ink3)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(done ? 0.45 : 1)
        }
        .padding(.vertical, 14)
        .animation(reduceMotion ? Motion.fade : .easeOut(duration: 0.25), value: done)
    }

    @ViewBuilder
    private var tile: some View {
        if entry.isBriefingEntry {
            DetailBriefingMark(size: 40)
                .accessibilityHidden(true)
        } else {
            SourceMark(source: entry.sourceKey.isEmpty ? "web" : entry.sourceKey, size: 40)
                .accessibilityHidden(true)
        }
    }

    /// "GitHub · 12월 6일 저장"
    private var metaLine: String {
        let label = entry.sourceLabel
        return label.isEmpty ? entry.savedOnText : label + " · " + entry.savedOnText
    }

    /// VoiceOver: 이름 → 한 줄 → 출처·날짜 → 다 봤어요
    private var spokenLabel: String {
        var parts: [String] = [entry.displayName]
        if let line = entry.displayLine { parts.append(line) }
        parts.append(metaLine)
        if done { parts.append("다 봤어요") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - 다 봤어요 체크

/// 오른쪽 체크(보이는 원 24, 누르는 영역 44). 안 함 = 회색 테두리 원, 함 = accent 원이 차오르고 흰 체크가 그려진다(trim).
/// 움직임 줄이기면 그리지 않고 짧은 페이드.
struct DoneCheck: View {
    let done: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 24

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(Palette.inkDisabled, lineWidth: 1.5)
                    .opacity(done ? 0 : 1)
                Circle()
                    .fill(Palette.accent)
                    .scaleEffect(done || reduceMotion ? 1 : 0.3)
                    .opacity(done ? 1 : 0)
                CheckMark()
                    .trim(from: 0, to: done || reduceMotion ? 1 : 0)
                    .stroke(Palette.onAccent, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .frame(width: side * 0.42, height: side * 0.32)
                    .opacity(done ? 1 : 0)
                    .animation(reduceMotion ? Motion.fade : .easeOut(duration: 0.28).delay(done ? 0.1 : 0), value: done)
            }
            .frame(width: side, height: side)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale(scale: 0.85, pressedTint: false))
        .animation(reduceMotion ? Motion.fade : .spring(response: 0.32, dampingFraction: 0.7), value: done)
        .accessibilityLabel("다 봤어요")
        .accessibilityValue(done ? "표시함" : "표시 안 함")
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}

/// 체크 표시 선(왼쪽 가운데 → 아래 → 오른쪽 위)
private struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.55))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}

// MARK: - 빈 화면

/// 저장한 것이 없을 때(I14): 가운데 레이더 원(천천히 돎) 안에 북마크 + 한 문장 + 버튼 하나(소식 보러 가기). 차례로 떠오른다.
struct SavedEmptyView: View {
    let action: () -> Void
    @ScaledMetric(relativeTo: .title) private var scope: CGFloat = 168
    @ScaledMetric(relativeTo: .title) private var badge: CGFloat = 52
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 48

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RadarScope(size: scope, ringOpacity: 0.3, sweepOpacity: 0.35)
                Circle()
                    .fill(Palette.accentSoft)
                    .frame(width: badge, height: badge)
                Image(systemName: "bookmark.fill")
                    .font(.system(size: badge * 0.38, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
            }
            .staggerIn(0)

            Text("기술 카드에서 저장하면 여기에 모여요")
                .font(Typo.rowMain)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.xl)
                .staggerIn(1)

            Button(action: action) {
                Text("소식 보러 가기")
                    .font(Typo.qaLabel)
                    .foregroundStyle(Palette.onAccent)
                    .lineLimit(1)
                    .padding(.horizontal, Space.xl)
                    .frame(minHeight: buttonHeight)
                    .background(Palette.accent, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScale(scale: 0.95, pressedTint: false))
            .padding(.top, 20)
            .staggerIn(2)
        }
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, Space.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}
