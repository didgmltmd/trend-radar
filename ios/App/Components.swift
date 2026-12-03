import SwiftUI

// 화면 공통 조각. 카드 모서리·여백·글자 크기를 여기서만 정해 화면마다 어긋나지 않게 한다.

enum Metrics {
    static let gutter: CGFloat = 20
    static let cardRadius: CGFloat = 20
    static let cardPadding: CGFloat = 18
    static let sectionGap: CGFloat = 28
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(Metrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

struct SectionTitle: View {
    let title: String
    var caption: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title3.weight(.bold))
            if let caption {
                Text(caption).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Metrics.sectionGap - 10)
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
                Image(systemName: model.snapshot.failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(model.snapshot.failed ? Color.orange : Color.green)
                Text(model.snapshot.failed ? "연결이 안 돼 \(TimeText.short(t)) 소식을 보여 줘요"
                                           : "\(TimeText.short(t)) 기준")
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

struct SourceChip: View {
    let source: String
    var body: some View {
        Label(SourceStyle.label(source), systemImage: SourceStyle.symbol(source))
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
    }
}

struct EmptyCard: View {
    let title: String
    let message: String
    var body: some View {
        Card {
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary)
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
                Image(systemName: "arrow.up.right").font(.caption2.weight(.bold))
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Color.accentColor.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
    }
}

func hostLabel(_ raw: String) -> String {
    guard let host = URL(string: raw)?.host else { return "원문" }
    return host.replacingOccurrences(of: "www.", with: "")
}
