import SwiftUI

struct HotView: View {
    @EnvironmentObject private var model: AppModel
    @State private var source: SourceFilter = .all

    enum SourceFilter: String, CaseIterable, Identifiable {
        case all = "모두", github = "GitHub", hn = "HN", hf = "HF 모델", papers = "논문"
        var id: String { rawValue }
    }

    private var feed: Feed? { model.snapshot.feed }

    private var items: [TrendItem] {
        guard let feed else { return [] }
        switch source {
        case .all: return feed.hot
        case .github: return feed.github ?? []
        case .hn: return feed.hackernews ?? []
        case .hf: return feed.hfModels ?? []
        case .papers: return feed.papers ?? []
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    UpdatedLine()
                    Picker("출처", selection: $source) {
                        ForEach(SourceFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if items.isEmpty {
                        EmptyCard(title: "받은 소식이 없어요", message: "아래로 당겨 다시 받아 보세요.")
                    } else {
                        Card {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                                Button { model.open(item.url) } label: {
                                    TrendRow(rank: i + 1, item: item)
                                }
                                .buttonStyle(.plain)
                                if i < items.count - 1 { Divider() }
                            }
                        }
                    }

                    if source == .all, let rel = feed?.releases, !rel.isEmpty {
                        SectionTitle(title: "주요 도구 새 버전")
                        Card {
                            ForEach(Array(rel.enumerated()), id: \.element.id) { i, r in
                                Button { model.open(r.url) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.title).font(.subheadline.weight(.semibold))
                                            Text(r.subtitle ?? "").font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(TimeText.relative(r.publishedAt))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if i < rel.count - 1 { Divider() }
                            }
                        }
                    }

                    if let sources = feed?.sources {
                        SourceStatusLine(sources: sources)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("지금 뜨는")
            .refreshable { await model.refresh() }
        }
    }
}

struct TrendRow: View {
    let rank: Int
    let item: TrendItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(rank)")
                .font(.system(.body, design: .rounded).weight(.heavy))
                .foregroundStyle(rank <= 3 ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                .frame(width: 22, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    SourceChip(source: item.source)
                    if item.isNew == true {
                        Text("NEW").font(.caption2.weight(.heavy)).foregroundStyle(.tint)
                    } else if let s = item.streakDays, s >= 2 {
                        Text("\(s)일째").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Text(item.metric ?? "")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                if let sub = item.subtitle, !sub.isEmpty {
                    Text(sub).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct SourceStatusLine: View {
    let sources: [SourceStatus]
    var body: some View {
        let failed = sources.filter { !$0.ok }
        Text(failed.isEmpty ? "출처 \(sources.count)곳 모두 받음"
                            : "받지 못한 출처: " + failed.map(\.name).joined(separator: ", "))
            .font(.caption)
            .foregroundStyle(failed.isEmpty ? Color.secondary : Color.orange)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 8)
    }
}
