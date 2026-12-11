import SwiftUI

// 그래픽 부품(개편 v3 명세 2장 "레이더" 모티프). 모티프는 다섯 가지만 쓴다: 레이더 원(RadarScope)·신호점(Blip)·
// 스파크라인(Sparkline)·굴러가는 숫자(Motion.swift RollingNumber)·출처 타일(SourceStyle). 그 밖의 장식은 만들지 않는다.
// 여기에는 미끄러지는 강조의 알약 세그먼트(PillSegment)와 새로고침 표시(RadarPing)도 둔다.
// 배경 루프는 LoopGate로 보일 때·앱이 앞에 있을 때만 돌고, 움직임 줄이기면 멈춘 그림 또는 짧은 페이드다.
// 정지 고리(RadarRings)와 대기 기호(RadarSweep)는 위젯도 쓰므로 Shared/Radar.swift에 그대로 둔다.

// MARK: - 스파크라인 (모티프 3)

/// 작은 선 그래프(D-4). 세로 눈금은 줄마다 0…그 줄 최댓값. 선 1.5pt(늘었음 accent, 그 밖 ink3, color로 바꿀 수 있음),
/// 마지막 점 4pt, 면 채움 없음. 점 1개면 가운데 짧은 선. 처음 보일 때 왼쪽에서 그려진다(trim, Motion.drawSeconds).
/// 움직임 줄이기면 그리지 않고 바로 보인다. 장식이라 VoiceOver에서 숨기고 줄 라벨이 대신 읽는다.
///
///     Sparkline(values: topic.series.map(\.value), emphasized: rising)
///     Sparkline(values: [3, 5, 9], emphasized: true, color: Palette.signal).frame(width: 44, height: 18)
struct Sparkline: View {
    private let values: [Int]
    private let emphasized: Bool
    private let color: Color?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0

    init(values: [Int], emphasized: Bool, color: Color? = nil) {
        self.values = values
        self.emphasized = emphasized
        self.color = color
    }

    var body: some View {
        let tint = color ?? (emphasized ? Palette.accent : Palette.ink3)
        ZStack {
            SparkShape(values: values, part: .line)
                .trim(from: 0, to: drawn)
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            SparkShape(values: values, part: .dot)
                .fill(tint)
                .opacity(drawn)
        }
        .onAppear {
            guard drawn < 1 else { return }
            if reduceMotion {
                drawn = 1
            } else {
                withAnimation(.easeOut(duration: Motion.drawSeconds)) {
                    drawn = 1
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct SparkShape: Shape {
    enum Part {
        case line, dot
    }

    let values: [Int]
    let part: Part

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !values.isEmpty else { return path }
        let area = rect.insetBy(dx: 2, dy: 2)
        let top = max(values.max() ?? 0, 0)

        func y(_ value: Int) -> CGFloat {
            guard top > 0 else { return area.maxY }
            return area.maxY - area.height * CGFloat(max(value, 0)) / CGFloat(top)
        }

        var points: [CGPoint] = []
        if values.count == 1 {
            let py = y(values[0])
            points = [CGPoint(x: area.midX - 6, y: py), CGPoint(x: area.midX + 6, y: py)]
        } else {
            let step = area.width / CGFloat(values.count - 1)
            for (i, value) in values.enumerated() {
                points.append(CGPoint(x: area.minX + step * CGFloat(i), y: y(value)))
            }
        }

        switch part {
        case .line:
            path.addLines(points)
        case .dot:
            if let last = points.last {
                path.addEllipse(in: CGRect(x: last.x - 2, y: last.y - 2, width: 4, height: 4))
            }
        }
        return path
    }
}

// MARK: - 레이더 원 (모티프 1)

/// 동심원 3개 + 천천히 도는 부채꼴(브리핑 머리 카드 배경·빈 화면). 보이는 탭에서, 화면에 나타나 있고 앱이 앞에 있을 때만 돈다(LoopGate).
/// 움직임 줄이기거나 spins가 false면 부채꼴이 멈춘 채 그려진다. 장식이라 VoiceOver에서 숨긴다.
///
///     RadarScope(size: 220, tint: Palette.onBrandAccent)          // 남색 카드 위
///     RadarScope(size: 96, ringOpacity: 0.5, spins: false)       // 빈 화면(멈춤)
struct RadarScope: View {
    private let size: CGFloat
    private let tint: Color
    private let ringOpacity: Double
    private let sweepOpacity: Double
    private let period: Double
    private let spins: Bool

    init(size: CGFloat, tint: Color = Palette.accent, ringOpacity: Double = 0.35, sweepOpacity: Double = 0.45,
         period: Double = Motion.sweepPeriod, spins: Bool = true) {
        self.size = size
        self.tint = tint
        self.ringOpacity = ringOpacity
        self.sweepOpacity = sweepOpacity
        self.period = period
        self.spins = spins
    }

    private static let radii: [CGFloat] = [0.34, 0.67, 1.0]
    private static let spread: Double = 60

    var body: some View {
        LoopGate { running in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !(running && spins))) { context in
                face(degrees: running && spins ? degrees(at: context.date) : 30)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func face(degrees: Double) -> some View {
        ZStack {
            ForEach(Self.radii, id: \.self) { r in
                Circle()
                    .strokeBorder(tint.opacity(ringOpacity), lineWidth: 1)
                    .frame(width: size * r, height: size * r)
            }
            ScopeSector(spread: Self.spread)
                .fill(AngularGradient(gradient: Gradient(colors: [tint.opacity(0), tint.opacity(sweepOpacity)]),
                                      center: .center,
                                      startAngle: .degrees(-90 - Self.spread),
                                      endAngle: .degrees(-90)))
                .rotationEffect(.degrees(degrees))
        }
        .frame(width: size, height: size)
    }

    private func degrees(at date: Date) -> Double {
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period)
        return t / period * 360
    }
}

/// 12시 방향에서 끝나는 부채꼴
private struct ScopeSector: Shape {
    let spread: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        p.move(to: center)
        p.addArc(center: center, radius: radius,
                 startAngle: .degrees(-90 - spread), endAngle: .degrees(-90),
                 clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: - 신호점 (모티프 2)

/// 작게 맥박 치는 점('새'·'지금 뜨는'). 가운데 점은 늘 그대로이고 바깥 고리만 퍼지며 사라진다(자리·크기는 size 그대로라 줄이 흔들리지 않음).
/// 보일 때·앱이 앞에 있을 때만 맥박 치고, 움직임 줄이기면 점만 있다. 뜻은 줄 라벨이 말하므로 VoiceOver에서 숨긴다.
///
///     Blip()                                   // signal 8pt
///     Blip(color: Palette.accent, size: 6)
struct Blip: View {
    private let color: Color
    private let size: CGFloat

    init(color: Color = Palette.signal, size: CGFloat = 8) {
        self.color = color
        self.size = size
    }

    var body: some View {
        LoopGate { running in
            ZStack {
                if running {
                    BlipPulse(color: color, size: size)
                }
                Circle()
                    .fill(color)
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct BlipPulse: View {
    let color: Color
    let size: CGFloat
    @State private var spread = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .scaleEffect(spread ? 2.8 : 1)
            .opacity(spread ? 0 : 0.45)
            // 이 두 값에만 되풀이 애니메이션을 건다(부모의 자리 이동을 끌고 가지 않게)
            .animation(.easeOut(duration: Motion.pulsePeriod).repeatForever(autoreverses: false), value: spread)
            .onAppear { spread = true }
    }
}

// MARK: - 레이더 핑 (새로고침 표시)

/// 새로고침 중에 머리 오른쪽에서 동심원이 가운데서 퍼져 나가는 작은 그림(I12). active가 아니면 그리지 않는다(자리는 size 그대로).
/// 움직임 줄이기면 퍼지지 않는 고리 하나 + 점이 짧게 나타난다. VoiceOver에는 "새로 받는 중"으로 읽힌다.
///
///     RadarPing(active: refreshing)
struct RadarPing: View {
    private let active: Bool
    private let size: CGFloat
    private let tint: Color

    init(active: Bool, size: CGFloat = 20, tint: Color = Palette.accent) {
        self.active = active
        self.size = size
        self.tint = tint
    }

    var body: some View {
        let spoken: String = active ? "새로 받는 중" : ""
        LoopGate { running in
            if active {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running)) { context in
                    face(phase: running ? phase(at: context.date) : 0.55)
                }
                .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .animation(Motion.fade, value: active)
        .accessibilityElement()
        .accessibilityLabel(spoken)
        .accessibilityHidden(!active)
    }

    private func face(phase: Double) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let p = (phase + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                Circle()
                    .strokeBorder(tint, lineWidth: 1.2)
                    .frame(width: size, height: size)
                    .scaleEffect(0.2 + 0.8 * p)
                    .opacity(1 - p)
            }
            Circle()
                .fill(tint)
                .frame(width: 5, height: 5)
        }
    }

    private func phase(at date: Date) -> Double {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Motion.pingPeriod) / Motion.pingPeriod
    }
}

// MARK: - 알약 세그먼트 (I6)

/// 고른 것 뒤의 강조 알약이 미끄러지는 선택 줄(matchedGeometryEffect). 두 모양:
/// - .track: 회색 알약 트랙 안에 같은 폭 칸(소식 구간: 지금 뜨는·새로 나온·X). 고른 칸 = raised 알약 + ink 굵은 글.
/// - .chips: 가로로 넘기는 칩 줄(소식 칩). 고른 칩 = accent 알약 + onAccent 글, 고르면 그 칩이 가운데로 온다. 좌우 여백은 스스로 넣는다(screenGutter).
/// 고르면 굵어져도 폭이 그대로다(굵은 글로 폭을 잡음). 사용자가 누를 때만 selection 햅틱. 움직임 줄이기면 강조가 미끄러지지 않고 짧게 바뀐다.
/// 높이는 @ScaledMetric(.subheadline) 36으로 고정(구간·칩을 바꿔도 머리 높이가 출렁이지 않음).
///
///     PillSegment(NewsSegment.visible, selection: $model.newsSegment) { $0.title }
///     PillSegment(chips, selection: $model.newsFilter, style: .chips) { $0.title }
struct PillSegment<Option: Hashable>: View {
    enum Style {
        case track, chips
    }

    private let options: [Option]
    @Binding private var selection: Option
    private let style: Style
    private let title: (Option) -> String
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groupedScreen) private var grouped
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 36
    @State private var tapTick = 0

    init(_ options: [Option], selection: Binding<Option>, style: Style = .track,
         title: @escaping (Option) -> String) {
        self.options = options
        self._selection = selection
        self.style = style
        self.title = title
    }

    var body: some View {
        Group {
            switch style {
            case .track:
                track
            case .chips:
                chips
            }
        }
        .sensoryFeedback(.selection, trigger: tapTick)
    }

    private var track: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                pill(option, height: height - 6)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(3)
        .frame(height: height)
        .background(Capsule().fill(grouped ? Palette.surfacePressed : Palette.surface))
    }

    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    ForEach(options, id: \.self) { option in
                        pill(option, height: height)
                            .id(option)
                    }
                }
                .screenGutter()
            }
            .onChange(of: selection) { _, newValue in
                withAnimation(reduceMotion ? nil : Motion.select) {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
        }
        .frame(height: height)
    }

    private func pill(_ option: Option, height: CGFloat) -> some View {
        let selected = option == selection
        return Button {
            guard option != selection else { return }
            tapTick += 1
            withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
                selection = option
            }
        } label: {
            ZStack {
                Text(title(option))
                    .font(Typo.rowSub.weight(.semibold))
                    .hidden()
                    .accessibilityHidden(true)
                Text(title(option))
                    .font(Typo.rowSub.weight(selected ? .semibold : .medium))
                    .foregroundStyle(foreground(selected))
            }
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(maxWidth: style == .track ? CGFloat.infinity : nil)
            .frame(height: height)
            .background {
                ZStack {
                    if style == .chips {
                        // surface는 다크에서 카드 색과 같아 카드 안 칩 바탕이 사라진다 → 한 단계 진한 surfacePressed
                        Capsule().fill(Palette.surfacePressed)
                    }
                    if selected {
                        Capsule()
                            .fill(style == .chips ? Palette.accent : Palette.raised)
                            .matchedGeometryEffect(id: "pill.selected", in: namespace)
                    }
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func foreground(_ selected: Bool) -> Color {
        guard selected else { return Palette.ink2 }
        return style == .chips ? Palette.onAccent : Palette.ink
    }
}
