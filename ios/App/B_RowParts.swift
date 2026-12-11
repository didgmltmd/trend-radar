import SwiftUI
import UIKit

// 소식 목록 줄의 개편 v3 부품(작업자 B 전용 파일). 토대 부품(Motion·Graphics·Shell)만 조합하고 색·움직임 값은 토큰을 쓴다.
// - NewsSourceTile: 줄 왼쪽 출처 타일(모티프 5)
// - NewsRowMetric: 줄 오른쪽 지표(굴러가는 숫자 + 작은 앞 낱말)
// - FreshNewsIDs·NewsFreshMarks·NewsFreshPill: 새로고침 뒤 새 항목 신호점과 "새 소식 N개" 알약(I12)
// - swipeToSave: 오른쪽으로 밀어 저장(I4). 저장되면 탭바 저장함으로 북마크가 날아간다(ShellState.launchSaveFlight)
// - segmentSwipe: 목록을 좌우로 밀어 구간 바꾸기(I6)
// - FrameBox·trackFrame: 다시 그리지 않고 줄의 전역 자리만 기억(저장 비행 출발점)
// - RowPreviewCard: 꾹 누르기 미리보기(I3)

// MARK: - 출처 타일

/// 출처색 옅은 면 위 출처 기호(둥근 네모). 글자 크기를 따라 커지되 큰 글씨에서도 1.4배까지만(줄이 타일로 꽉 차지 않게).
/// onBrand면 남색 바탕(넘겨 보기) 위 모양: 출처색 다크 값 + 흰 기운 면.
struct NewsSourceTile: View {
    private let source: String
    private let size: CGFloat
    private let onBrand: Bool
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1
    @Environment(\.colorScheme) private var colorScheme

    init(source: String, size: CGFloat = 40, onBrand: Bool = false) {
        self.source = source
        self.size = size
        self.onBrand = onBrand
    }

    var body: some View {
        let side = size * min(max(scale, 1), 1.4)
        let tint = SourceStyle.color(source, onBrand ? .dark : colorScheme)
        let fill = onBrand ? tint.opacity(0.22) : tint.opacity(colorScheme == .dark ? 0.18 : 0.12)
        Image(systemName: SourceStyle.symbol(source))
            .resizable()
            .scaledToFit()
            .frame(width: side * 0.46, height: side * 0.46)
            .foregroundStyle(tint)
            .frame(width: side, height: side)
            .background(fill, in: RoundedRectangle(cornerRadius: side * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - 줄 오른쪽 지표

/// 목록 지표: 위 = 숫자(굴러가는 숫자, numeral) + 짧은 꼬리("점"), 아래 = 앞 낱말("오늘 별"·"좋아요", fine ink3).
/// 강조(늘어난 별)는 accent, 그 밖은 ink. 꼬리가 길면(X의 " · 리포스트 56") 화면에서는 빼고 VoiceOver 라벨이 읽는다.
struct NewsRowMetric: View {
    let parts: MetricParts

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                RollingNumber(value: Self.number(parts.value), text: parts.value, font: Typo.numeral,
                              color: parts.emphasized ? Palette.accent : Palette.ink)
                if let suffix = parts.suffix, suffix.count <= 3 {
                    Text(suffix)
                        .font(Typo.fine)
                        .foregroundStyle(Palette.ink3)
                }
            }
            if let lead = parts.lead {
                Text(lead)
                    .font(Typo.fine)
                    .foregroundStyle(Palette.ink3)
            }
        }
        .lineLimit(1)
    }

    /// "+3,341" → 3341. 숫자가 아니면 0(굴러가는 숫자의 방향 값으로만 쓴다. 화면 글은 그대로).
    static func number(_ text: String) -> Double {
        let kept = text.filter { $0.isNumber || $0 == "." || $0 == "-" || $0 == "−" }
            .replacingOccurrences(of: "−", with: "-")
        return Double(kept) ?? 0
    }
}

// MARK: - 새 항목 (I12)

struct FreshNewsIDsKey: EnvironmentKey {
    static let defaultValue: Set<String> = []
}

extension EnvironmentValues {
    /// 방금 새로고침으로 새로 들어온 항목 id(소식 탭이 넣는다). 줄이 잠깐 신호점을 맥박 친다. 다른 화면에서는 늘 비어 있다.
    var freshNewsIDs: Set<String> {
        get { self[FreshNewsIDsKey.self] }
        set { self[FreshNewsIDsKey.self] = newValue }
    }
}

/// 받은 피드가 바뀔 때마다 전에 없던 id를 세어 "새 소식 N개" 알약(2.6초)과 줄 신호점(6초)을 켠다.
/// 처음 받은 것(전에 아는 id가 없음)은 새 것으로 치지 않는다.
@MainActor
final class NewsFreshMarks: ObservableObject {
    @Published private(set) var ids: Set<String> = []
    @Published private(set) var announced: Int?
    private var known: Set<String> = []
    private var clearTask: Task<Void, Never>?

    func update(with all: [String], reduceMotion: Bool) {
        let now = Set(all)
        defer { if !now.isEmpty { known = now } }
        guard !known.isEmpty, !now.isEmpty else { return }
        let added = now.subtracting(known)
        guard !added.isEmpty else { return }
        let animation = reduceMotion ? Motion.fade : Motion.slide
        withAnimation(animation) {
            ids = added
            announced = added.count
        }
        clearTask?.cancel()
        clearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(animation) { self?.announced = nil }
            try? await Task.sleep(nanoseconds: 3_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.fade) { self?.ids = [] }
        }
    }

    /// 알약을 눌러 맨 위로 갔으면 알약만 바로 걷는다(신호점은 남김)
    func dismissPill() {
        withAnimation(Motion.fade) { announced = nil }
    }
}

/// "새 소식 N개" 알약: 떠 있는 면(raised) + 작은 그림자, 신호점이 맥박. 위에서 내려왔다 사라진다(움직임 줄이기면 페이드).
struct NewsFreshPill: View {
    let count: Int
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 34

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                Blip(size: 7)
                Text("새 소식 \(count)개")
                    .font(Typo.qaLabel)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .contentTransition(.numericText(value: Double(count)))
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.accent)
            }
            .padding(.horizontal, 14)
            .frame(height: height)
            .background(Capsule().fill(Palette.raised))
            .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5))
            .elevation(Elevation.raised)
        }
        .buttonStyle(PressScale(scale: 0.94, pressedTint: false))
        .accessibilityLabel("새 소식 \(count)개, 맨 위로")
    }
}

// MARK: - 줄의 전역 자리

/// 줄의 전역 자리를 담는 상자. 값이 바뀌어도 화면을 다시 그리지 않는다(스크롤마다 줄이 다시 그려지지 않게).
final class RowFrameBox {
    var rect: CGRect = .zero
}

extension View {
    /// 이 뷰의 전역 자리를 box에 적어 둔다(다시 그리지 않음).
    func trackFrame(_ box: RowFrameBox) -> some View {
        onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { rect in
            box.rect = rect
        }
    }
}

// MARK: - 밀어서 저장 (I4)

/// 가로 끌기 방향 정하기(처음 몇 pt로 가로·세로를 정하고 그 뒤로는 바꾸지 않는다)
private enum DragAxis {
    case undecided, horizontal, vertical
}

enum NewsSwipeZone {
    /// 왼쪽 가장자리 이 폭 안에서 시작한 오른쪽 끌기는 줄 저장이 아니라 구간 넘기기(segmentSwipe)다.
    static let edge: CGFloat = 28
    /// 저장이 되는 끌기 거리
    static let saveThreshold: CGFloat = 88
    /// 구간이 넘어가는 끌기 거리
    static let pageThreshold: CGFloat = 72
}

private struct SwipeToSave: ViewModifier {
    let saved: Bool
    let enabled: Bool
    let toggle: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.insideCard) private var insideCard
    @Environment(\.groupedScreen) private var grouped
    @State private var dx: CGFloat = 0
    @State private var axis: DragAxis = .undecided
    @State private var armed = false
    @State private var armTick = 0

    func body(content: Content) -> some View {
        content
            // 밀리는 동안만 줄에 바탕을 깔아 뒤의 북마크가 글 사이로 비치지 않게
            .background {
                if dx > 0 {
                    insideCard ? Palette.card : (grouped ? Palette.grouped : Palette.canvas)
                }
            }
            .offset(x: dx)
            .background(alignment: .leading) {
                reveal
            }
            .horizontalPan(enabled: enabled, onChanged: changed, onEnded: ended)
            .sensoryFeedback(.selection, trigger: armTick)
            .accessibilityAction(named: saved ? "저장 취소" : "저장") {
                toggle()
            }
    }

    /// 줄이 밀려난 자리에 드러나는 북마크(문턱을 넘으면 accent 원이 차오름)
    private var reveal: some View {
        let progress = min(dx / NewsSwipeZone.saveThreshold, 1)
        return ZStack {
            Circle()
                .fill(armed ? Palette.accent : Palette.surface)
                .frame(width: 40, height: 40)
                .scaleEffect(reduceMotion ? 1 : 0.6 + 0.4 * progress)
            Image(systemName: saved ? "bookmark.slash.fill" : "bookmark.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(armed ? Palette.onAccent : Palette.ink2)
        }
        .opacity(Double(progress))
        .padding(.leading, Space.l)
        .animation(Motion.select, value: armed)
        .accessibilityHidden(true)
    }

    private func changed(_ value: PanValue) {
        if axis == .undecided {
            let w = abs(value.translation.width), h = abs(value.translation.height)
            guard w > 8 || h > 8 else { return }
            let horizontal = w > h * 1.4 && value.translation.width > 0
                && value.startLocation.x > NewsSwipeZone.edge
            axis = horizontal ? .horizontal : .vertical
        }
        guard axis == .horizontal else { return }
        let raw = max(value.translation.width, 0)
        // 문턱 뒤로는 고무줄처럼 덜 따라온다
        let shown = raw <= NewsSwipeZone.saveThreshold
            ? raw : NewsSwipeZone.saveThreshold + (raw - NewsSwipeZone.saveThreshold) * 0.3
        dx = shown
        let nowArmed = raw >= NewsSwipeZone.saveThreshold
        if nowArmed != armed {
            armed = nowArmed
            if nowArmed { armTick += 1 }
        }
    }

    private func ended(_ value: PanValue) {
        let fire = axis == .horizontal && armed
        axis = .undecided
        armed = false
        withAnimation(Motion.press(reduce: reduceMotion)) {
            dx = 0
        }
        if fire { toggle() }
    }
}

extension View {
    /// 오른쪽으로 밀어 저장/저장 취소(I4). 왼쪽 가장자리에서 시작한 끌기와 왼쪽 끌기는 구간 넘기기에 양보한다.
    /// VoiceOver에는 같은 일을 하는 동작("저장"/"저장 취소")을 단다.
    func swipeToSave(saved: Bool, enabled: Bool = true, toggle: @escaping () -> Void) -> some View {
        modifier(SwipeToSave(saved: saved, enabled: enabled, toggle: toggle))
    }
}

// MARK: - 좌우로 밀어 구간 바꾸기 (I6)

private struct SegmentSwipe<Option: Hashable>: ViewModifier {
    let options: [Option]
    @Binding var selection: Option
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var axis: DragAxis = .undecided
    @State private var tick = 0

    func body(content: Content) -> some View {
        content
            .horizontalPan(onChanged: changed, onEnded: ended)
            .sensoryFeedback(.selection, trigger: tick)
    }

    private func changed(_ value: PanValue) {
        guard axis == .undecided else { return }
        let w = abs(value.translation.width), h = abs(value.translation.height)
        guard w > 10 || h > 10 else { return }
        axis = w > h * 1.6 ? .horizontal : .vertical
    }

    private func ended(_ value: PanValue) {
        defer { axis = .undecided }
        guard axis == .horizontal, let i = options.firstIndex(of: selection) else { return }
        let dx = value.translation.width
        var next: Int?
        if dx < -NewsSwipeZone.pageThreshold {
            next = i + 1
        } else if dx > NewsSwipeZone.pageThreshold, value.startLocation.x <= NewsSwipeZone.edge {
            next = i - 1
        }
        guard let next, options.indices.contains(next) else { return }
        tick += 1
        withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
            selection = options[next]
        }
    }
}

extension View {
    /// 목록을 왼쪽으로 밀면 다음 구간, 왼쪽 가장자리에서 오른쪽으로 밀면 앞 구간(I6).
    /// 가운데서 오른쪽으로 미는 것은 줄 저장(swipeToSave)이 쓴다.
    func segmentSwipe<Option: Hashable>(_ options: [Option], selection: Binding<Option>) -> some View {
        modifier(SegmentSwipe(options: options, selection: selection))
    }
}

// MARK: - 가로 끌기 (세로 스크롤을 막지 않음)

/// 가로 끌기가 끝난 직후의 줄 누르기를 막는다. iOS 18부터 SwiftUI 버튼은 UIKit 팬이 손가락을 가져가도 손을 뗄 때 눌림을 보내서
/// (2회차 캡처: 밀어서 저장과 함께 기술 카드가 열림) 줄 버튼이 이 값을 보고 누르기를 버린다.
@MainActor
enum PanTapGuard {
    private static var active = false
    private static var endedAt = Date.distantPast

    /// 가로 끌기 중이거나 끝난 지 0.4초 안이면 true
    static var suppressesTap: Bool {
        active || Date().timeIntervalSince(endedAt) < 0.4
    }

    static func began() {
        active = true
    }

    static func ended() {
        guard active else { return }
        active = false
        endedAt = Date()
    }
}

/// 가로 끌기 값(전역 = 창 좌표)
struct PanValue {
    var translation: CGSize
    var startLocation: CGPoint
}

extension View {
    /// 스크롤 안의 가로 끌기. iOS 18부터는 SwiftUI DragGesture가 스크롤 안에 있으면 세로 스크롤을 막아서(1회차 화면에서 확인),
    /// 처음 움직임이 가로일 때만 시작하는 UIKit 팬(HorizontalPanGesture)을 쓴다. 세로로 시작한 끌기는 스크롤이 가져간다.
    /// iOS 17은 동시 DragGesture(스크롤과 함께 인식)를 쓴다.
    @ViewBuilder
    func horizontalPan(enabled: Bool = true, onChanged: @escaping (PanValue) -> Void,
                       onEnded: @escaping (PanValue) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            gesture(HorizontalPanGesture(enabled: enabled, onChanged: onChanged, onEnded: onEnded))
        } else {
            simultaneousGesture(
                DragGesture(minimumDistance: 14, coordinateSpace: .global)
                    .onChanged { value in
                        let w = abs(value.translation.width), h = abs(value.translation.height)
                        if w > 10, w > h { PanTapGuard.began() }
                        onChanged(PanValue(translation: value.translation, startLocation: value.startLocation))
                    }
                    .onEnded { value in
                        PanTapGuard.ended()
                        onEnded(PanValue(translation: value.translation, startLocation: value.startLocation))
                    },
                including: enabled ? .all : .subviews
            )
        }
    }
}

/// 가로로 시작할 때만 인식하는 팬. 다른 인식기(스크롤·바깥 가로 끌기)와 동시에 인식한다.
@available(iOS 18.0, *)
private struct HorizontalPanGesture: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let onChanged: (PanValue) -> Void
    let onEnded: (PanValue) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.isEnabled = enabled
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let t = recognizer.translation(in: nil)
        let location = recognizer.location(in: nil)
        if recognizer.state == .began {
            context.coordinator.start = CGPoint(x: location.x - t.x, y: location.y - t.y)
            PanTapGuard.began()
        }
        let value = PanValue(translation: CGSize(width: t.x, height: t.y), startLocation: context.coordinator.start)
        switch recognizer.state {
        case .began, .changed:
            onChanged(value)
        case .ended, .cancelled, .failed:
            PanTapGuard.ended()
            onEnded(value)
        default:
            break
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start: CGPoint = .zero

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: nil)
            return abs(v.x) > abs(v.y) * 1.3
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

// MARK: - 꾹 누르기 미리보기 (I3)

/// 꾹 누르기 미리보기: 출처 타일·이름·한국어 한 줄·지표 칸. 환경 객체 없이 값만으로 그린다(미리보기는 따로 떠서).
struct RowPreviewCard: View {
    let source: String
    let sourceLabel: String
    let name: String
    let line: String?
    let what: String?
    let stats: [StatCell]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.s) {
                NewsSourceTile(source: source, size: 28)
                Text(sourceLabel)
                    .font(Typo.eyebrowStrong)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
            }
            Text(name)
                .font(Typo.cardTitle)
                .foregroundStyle(Palette.ink)
                .lineLimit(2)
                .padding(.top, Space.m)
            if let line {
                Text(line)
                    .font(Typo.bodyLede)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.xs)
            }
            if let what {
                Text(what)
                    .font(Typo.rowSub)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.s)
            }
            if !stats.isEmpty {
                HStack(spacing: Space.s) {
                    ForEach(stats) { cell in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(cell.value)
                                .font(Typo.stat)
                                .foregroundStyle(cell.emphasized ? Palette.accent : Palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if !cell.caption.isEmpty {
                                Text(cell.caption)
                                    .font(Typo.fine)
                                    .foregroundStyle(Palette.ink3)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, Space.m)
                        .padding(.vertical, Space.s)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                    }
                }
                .padding(.top, Space.l)
            }
        }
        .padding(Space.gutter)
        .frame(width: 340, alignment: .leading)
        .background(Palette.canvas)
    }
}
