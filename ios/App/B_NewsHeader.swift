import SwiftUI

// 소식 고정 머리의 칩 줄(개편 v3 I6, 작업자 B 전용 파일).
// 토대 PillSegment(.chips)와 같은 모양(고른 칩 = accent 알약이 미끄러짐)에 소식 칩만의 두 가지를 더했다:
// 이번 수집에서 실패한 출처 칩 앞의 경고 기호(D-2 ③), 보이는 높이는 그대로 두고 누르는 영역만 44로 넓히기(C-3).

/// 가로로 넘기는 칩 줄. 높이 36(@ScaledMetric .subheadline, PillSegment와 같음)이라 구간·칩이 바뀌어도 머리 높이가 같다.
/// 고르면 강조 알약이 미끄러져 옮겨 가고 그 칩이 가운데로 온다. 누를 때만 selection 햅틱. 좌우 여백은 스스로 넣는다.
struct NewsChipRow: View {
    private let options: [NewsFilter]
    @Binding private var selection: NewsFilter
    private let failed: (NewsFilter) -> Bool
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 36
    @State private var tapTick = 0

    init(_ options: [NewsFilter], selection: Binding<NewsFilter>, failed: @escaping (NewsFilter) -> Bool) {
        self.options = options
        self._selection = selection
        self.failed = failed
    }

    /// 보이는 높이는 지키고 누르는 영역만 44로(스크롤 자체를 위아래로 키우고 바깥 배치는 음수 여백으로 그대로)
    private var hitPad: CGFloat {
        max(0, (44 - height) / 2)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    ForEach(options) { option in
                        chip(option)
                            .id(option.id)
                    }
                }
                .screenGutter()
                .padding(.vertical, hitPad)
            }
            .onChange(of: selection) { _, newValue in
                withAnimation(reduceMotion ? nil : Motion.select) {
                    proxy.scrollTo(newValue.id, anchor: .center)
                }
            }
        }
        .frame(height: height + hitPad * 2)
        .padding(.vertical, -hitPad)
        .sensoryFeedback(.selection, trigger: tapTick)
    }

    private func chip(_ option: NewsFilter) -> some View {
        let selected = option == selection
        return Button {
            guard option != selection else { return }
            tapTick += 1
            withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
                selection = option
            }
        } label: {
            HStack(spacing: Space.xs) {
                if failed(option) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(Typo.rowSub)
                        .foregroundStyle(selected ? Palette.onAccent : Palette.warning)
                        .accessibilityLabel("받지 못함")
                }
                // 고르면 굵어져도 칩 폭이 그대로이게 굵은 글로 폭을 잡고 그 위에 보이는 글을 둔다(뒤 칩이 밀리지 않음)
                ZStack {
                    Text(option.title)
                        .font(Typo.rowSub.weight(.semibold))
                        .hidden()
                        .accessibilityHidden(true)
                    Text(option.title)
                        .font(Typo.rowSub.weight(selected ? .semibold : .medium))
                        .foregroundStyle(selected ? Palette.onAccent : Palette.ink2)
                }
                .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(height: height)
            .background {
                ZStack {
                    Capsule().fill(Palette.surface)
                    if selected {
                        Capsule()
                            .fill(Palette.accent)
                            .matchedGeometryEffect(id: "news.chip.selected", in: namespace)
                    }
                }
            }
            .contentShape(Capsule())
            .hitArea(vertical: hitPad)
        }
        .buttonStyle(PressScale(scale: 0.95, pressedTint: false))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
