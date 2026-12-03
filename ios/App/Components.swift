import SwiftUI

// 화면 공통 조각. 모서리·여백·글자 크기·움직임을 여기서만 정해 화면마다 어긋나지 않게 한다.

enum Metrics {
    static let gutter: CGFloat = 20
    static let cardRadius: CGFloat = 22
    static let cardPadding: CGFloat = 18
}

// MARK: - 카드와 머리말

struct Card<Content: View>: View {
    var padding: CGFloat = Metrics.cardPadding
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.04), radius: 12, y: 4)
    }
}

/// 남색 브랜드 면. 화면마다 주인공 하나에만 쓴다.
struct BrandCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    Brand.gradient
                    ZStack {
                        ForEach([70.0, 130.0, 190.0], id: \.self) { r in
                            Circle().stroke(.white.opacity(0.07), lineWidth: 1).frame(width: r * 2, height: r * 2)
                        }
                        Circle().fill(Brand.glow.opacity(0.4)).frame(width: 120, height: 120).blur(radius: 50)
                    }
                    .offset(x: 90, y: -90)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Brand.deep.opacity(0.25), radius: 18, y: 8)
    }
}

/// 화면 맨 위 큰 제목 + 갱신 상태. 내비게이션 막대 대신 써서 토스처럼 제목이 본문과 이어지게 한다.
struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 30, weight: .heavy))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            UpdatedLine()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }
}

struct SectionTitle: View {
    let title: String
    var count: Int? = nil
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 20, weight: .bold))
                if let count {
                    Text("\(count)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Brand.glow)
                        .padding(.horizontal, 7).frame(height: 20)
                        .background(Brand.glow.opacity(0.12), in: Capsule())
                }
            }
            if let caption {
                Text(caption).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 22)
    }
}

struct UpdatedLine: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 6) {
            if model.loading {
                ProgressView().controlSize(.mini)
                Text("새 소식을 받는 중")
            } else if let t = TimeText.date(model.snapshot.feed?.generatedAt) {
                Circle()
                    .fill(model.snapshot.failed ? Color.orange : Color.green)
                    .frame(width: 7, height: 7)
                Text(model.snapshot.failed ? "연결이 안 돼 \(TimeText.short(t)) 소식을 보여 줘요"
                                           : "\(TimeText.short(t))에 모은 소식")
            } else {
                Text(" ")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(height: 18)
        .animation(.easeInOut(duration: 0.2), value: model.loading)
    }
}

// MARK: - 움직임

/// 누를 때 살짝 작아지는 효과
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 목록이 한 줄씩 차례로 떠오르게. 움직임 줄이기 설정이면 바로 보인다.
struct AppearIn: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85).delay(Double(min(index, 10)) * 0.04)) {
                    shown = true
                }
            }
    }
}

extension View {
    func appearIn(_ index: Int) -> some View { modifier(AppearIn(index: index)) }
}

/// 불러오는 동안 같은 크기의 회색 자리를 보여 줘서, 다 받은 뒤 화면이 튀지 않게 한다.
struct SkeletonList: View {
    var rows = 5
    @State private var phase = false

    var body: some View {
        Card {
            ForEach(0..<rows, id: \.self) { _ in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 10).frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 4).frame(height: 14)
                        RoundedRectangle(cornerRadius: 4).frame(width: 140, height: 10)
                    }
                }
                .frame(height: 52)
            }
        }
        .foregroundStyle(Color.primary.opacity(phase ? 0.05 : 0.1))
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { phase = true }
        }
    }
}

// MARK: - 작은 조각

struct EmptyCard: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        Card {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Brand.glow)
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
        }
    }
}

struct LinkButton: View {
    @EnvironmentObject private var model: AppModel
    let title: String
    let url: String

    var body: some View {
        Button { model.open(url) } label: {
            HStack(spacing: 4) {
                Text(title).lineLimit(1)
                Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold))
            }
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 12)
            .frame(height: 32)
            .foregroundStyle(Brand.glow)
            .background(Brand.glow.opacity(0.1), in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

struct LinkRow: View {
    let links: [String]
    var body: some View {
        if !links.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(links, id: \.self) { LinkButton(title: hostLabel($0), url: $0) }
                }
            }
        }
    }
}

func hostLabel(_ raw: String) -> String {
    guard let host = URL(string: raw)?.host else { return "원문" }
    return host.replacingOccurrences(of: "www.", with: "")
}
