import SwiftUI

// 브랜드 그림(명세 C-7). 대기·빈·오류 자리에만 쓴다. 점 레이더·모서리 고리 장식은 쓰지 않는다.

/// 점 없는 고리 3개(반지름 0.33 / 0.66 / 1.0, 선 1pt). 장식이라 VoiceOver에서 숨긴다.
struct RadarRings: View {
    private let size: CGFloat
    private let color: Color

    init(size: CGFloat, color: Color = .secondary) {
        self.size = size
        self.color = color
    }

    private static let radii: [CGFloat] = [0.33, 0.66, 1.0]

    var body: some View {
        ZStack {
            ForEach(Self.radii, id: \.self) { r in
                Circle()
                    .strokeBorder(color, lineWidth: 1)
                    .frame(width: size * r, height: size * r)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 고리 + 12시 방향 50° 부채꼴이 2.4초에 한 바퀴 도는 대기 기호(앱의 유일한 그라데이션).
/// 움직임 줄이기면 멈춘 부채꼴을 그린다.
struct RadarSweep: View {
    private let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(size: CGFloat) {
        self.size = size
    }

    private static let period: Double = 2.4
    private static let spread: Double = 50

    var body: some View {
        Group {
            if reduceMotion {
                face(degrees: 0)
            } else {
                TimelineView(.animation) { context in
                    face(degrees: Self.degrees(at: context.date))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func face(degrees: Double) -> some View {
        let tint = Palette.accent
        return ZStack {
            RadarRings(size: size, color: tint.opacity(0.6))
            SweepSector(spread: Self.spread)
                .fill(AngularGradient(gradient: Gradient(colors: [tint.opacity(0), tint.opacity(0.65)]),
                                      center: .center,
                                      startAngle: .degrees(-90 - Self.spread),
                                      endAngle: .degrees(-90)))
                .rotationEffect(.degrees(degrees))
        }
        .frame(width: size, height: size)
    }

    private static func degrees(at date: Date) -> Double {
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period)
        return t / period * 360
    }
}

/// 12시 방향에서 끝나는 부채꼴
private struct SweepSector: Shape {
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
