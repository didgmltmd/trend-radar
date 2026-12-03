import SwiftUI

struct HotView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filter: SourceFilter = .all
    @Namespace private var chipSpace

    enum SourceFilter: String, CaseIterable, Identifiable {
        case all = "모두", github = "GitHub", hn = "Hacker News", hf = "HF 모델", papers = "논문"
        var id: String { rawValue }
    }

    private var feed: Feed? { model.snapshot.feed }

    private var items: [TrendItem] {
        guard let feed else { return [] }
        switch filter {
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
                    ScreenHeader(title: "지금 뜨는", subtitle: "GitHub · Hacker News · Hugging Face를 3시간마다 모아요")
                    chips

                    if items.isEmpty {
                        if model.loading { SkeletonList() } else {
                            EmptyCard(symbol: "antenna.radiowaves.left.and.right", title: "받은 소식이 없어요",
                                      message: "아래로 당겨 다시 받아 보세요.")
                        }
                    } else {
                        if let top = items.first {
                            TopCard(item: top) { model.show(top) }
                                .appearIn(0)
                        }
                        Card(padding: 6) {
                            VStack(spacing: 0) {
                                ForEach(Array(items.dropFirst().enumerated()), id: \.element.id) { i, item in
                                    Button { model.show(item) } label: {
                                        TrendRow(rank: i + 2, item: item)
                                    }
                                    .buttonStyle(PressableStyle())
                                    .appearIn(i + 1)
                                    if i < items.count - 2 { Divider().padding(.leading, 62) }
                                }
                            }
                        }
                    }

                    if filter == .all, let rel = feed?.releases, !rel.isEmpty {
                        SectionTitle(title: "주요 도구 새 버전")
                        ReleaseStrip(releases: rel)
                    }

                    if let sources = feed?.sources {
                        SourceStatusLine(sources: sources)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 40)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await model.refresh() }
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SourceFilter.allCases) { f in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { filter = f }
                    } label: {
                        Text(f.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .foregroundStyle(filter == f ? Color.white : Color.primary.opacity(0.75))
                            .background {
                                if filter == f {
                                    Capsule().fill(Brand.deep).matchedGeometryEffect(id: "chip", in: chipSpace)
                                } else {
                                    Capsule().fill(Color(.secondarySystemGroupedBackground))
                                }
                            }
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .scrollClipDisabled()
    }
}

/// 1위: 화면의 주인공
struct TopCard: View {
    @EnvironmentObject private var model: AppModel
    let item: TrendItem
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            BrandCard {
                HStack(spacing: 8) {
                    Text("1위")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Brand.deep)
                        .padding(.horizontal, 8).frame(height: 22)
                        .background(Brand.soft, in: Capsule())
                    Label(SourceStyle.label(item.source), systemImage: SourceStyle.symbol(item.source))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    if item.isNew == true { NewTag(onDark: true) }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(ItemText.title(item))
                        .font(.system(size: 24, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(ItemText.oneLine(item, model.snapshot))
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)
                }
                HStack {
                    MetricPill(text: item.metric ?? "", onDark: true)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(PressableStyle())
    }
}

struct TrendRow: View {
    @EnvironmentObject private var model: AppModel
    let rank: Int
    let item: TrendItem

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(rank <= 3 ? AnyShapeStyle(Brand.glow) : AnyShapeStyle(.tertiary))
                .frame(width: 20)
            SourceBadge(source: item.source, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(ItemText.title(item))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if item.isNew == true { NewTag() }
                }
                Text(ItemText.oneLine(item, model.snapshot))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            MetricPill(text: MetricText.compact(item))
        }
        .frame(height: 60)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
    }
}

struct NewTag: View {
    var onDark = false
    var body: some View {
        Text("NEW")
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(onDark ? Brand.deep : .white)
            .padding(.horizontal, 5).frame(height: 15)
            .background(onDark ? Brand.soft : Brand.glow, in: Capsule())
    }
}

struct ReleaseStrip: View {
    @EnvironmentObject private var model: AppModel
    let releases: [TrendItem]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(releases) { r in
                    Button { model.open(r.url) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            SourceBadge(source: "releases", size: 28)
                            Text(r.title).font(.system(size: 15, weight: .bold)).foregroundStyle(.primary).lineLimit(1)
                            Text(r.subtitle ?? "").font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary).lineLimit(1)
                            Text(TimeText.relative(r.publishedAt)).font(.system(size: 11)).foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .frame(width: 150, height: 132, alignment: .topLeading)
                        .background(Color(.secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .scrollClipDisabled()
    }
}

struct SourceStatusLine: View {
    let sources: [SourceStatus]
    var body: some View {
        let failed = sources.filter { !$0.ok }
        Text(failed.isEmpty ? "출처 \(sources.count)곳에서 모두 받았어요"
                            : "받지 못한 출처: " + failed.map(\.name).joined(separator: ", "))
            .font(.caption)
            .foregroundStyle(failed.isEmpty ? Color.secondary : Color.orange)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 16)
    }
}
