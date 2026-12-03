import Charts
import SwiftUI

struct TopicsView: View {
    @EnvironmentObject private var model: AppModel

    private var feed: Feed? { model.snapshot.feed }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ScreenHeader(title: "추세", subtitle: "어떤 주제에 관심이 몰리는지 날마다 세어요")
                    if let feed, let lead = feed.topics.first {
                        NavigationLink(value: lead) { LeadTopicCard(topic: lead, historyDays: feed.historyDays ?? 1) }
                            .buttonStyle(PressableStyle())
                            .appearIn(0)

                        SectionTitle(title: "모든 주제", count: feed.topics.count,
                                     caption: (feed.historyDays ?? 1) < 2
                                        ? "기록이 쌓이는 중이에요. 내일부터 평소보다 늘었는지 보여 줘요."
                                        : "평소보다 많이 늘어난 순서")
                        Card(padding: 6) {
                            VStack(spacing: 0) {
                                ForEach(Array(feed.topics.dropFirst().enumerated()), id: \.element.id) { i, t in
                                    NavigationLink(value: t) { TopicRow(topic: t) }
                                        .buttonStyle(PressableStyle())
                                        .appearIn(i + 1)
                                    if i < feed.topics.count - 2 { Divider().padding(.leading, 14) }
                                }
                            }
                        }
                        Text("GitHub Trending, Hacker News, Hugging Face 모델·논문에 올라온 항목 가운데 주제 낱말이 들어간 수예요.")
                            .font(.caption).foregroundStyle(.secondary)
                            .padding(.horizontal, 4).padding(.top, 4)
                    } else if model.loading {
                        SkeletonList()
                    } else {
                        EmptyCard(symbol: "chart.line.uptrend.xyaxis", title: "받은 추세가 없어요",
                                  message: "아래로 당겨 다시 받아 보세요.")
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 40)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Topic.self) { TopicDetail(topic: $0) }
            .refreshable { await model.refresh() }
        }
    }
}

/// 가장 눈에 띄는 주제 하나를 크게
struct LeadTopicCard: View {
    let topic: Topic
    let historyDays: Int

    var body: some View {
        BrandCard {
            HStack {
                Text(historyDays < 2 ? "오늘 가장 많이 나온 주제" : "평소보다 가장 많이 늘어난 주제")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Brand.soft)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                Text(topic.name)
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(topic.today)")
                    .font(.system(size: 40, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text("건").font(.system(size: 15, weight: .bold)).foregroundStyle(.white.opacity(0.7))
            }
            if topic.series.count >= 2 {
                TrendChart(points: topic.series, onDark: true).frame(height: 70)
            }
            if !topic.examples.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(topic.examples.prefix(3), id: \.self) { e in
                        Text("· " + e).font(.system(size: 13)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                    }
                }
            }
        }
        .multilineTextAlignment(.leading)
    }
}

struct TopicRow: View {
    let topic: Topic

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(topic.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                Text(changeText)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(rising ? AnyShapeStyle(Brand.glow) : AnyShapeStyle(.secondary))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Sparkline(points: topic.series).frame(width: 72, height: 26)
            Text("\(topic.today)")
                .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(width: 36, alignment: .trailing)
        }
        .frame(height: 58)
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
    }

    private var rising: Bool { (topic.change ?? 0) >= 0.5 }

    private var changeText: String {
        guard let c = topic.change, let avg = topic.average else { return "오늘 처음 셌어요" }
        if abs(c) < 0.5 { return "평소(\(String(format: "%.1f", avg))건)와 비슷해요" }
        return c > 0 ? "평소보다 \(Int(c.rounded()))건 늘었어요" : "평소보다 \(Int((-c).rounded()))건 줄었어요"
    }
}

struct Sparkline: View {
    let points: [TopicPoint]
    var body: some View {
        if points.count < 2 {
            Capsule().fill(Color.primary.opacity(0.08)).frame(height: 4)
        } else {
            TrendChart(points: points, onDark: false, minimal: true)
        }
    }
}

struct TrendChart: View {
    let points: [TopicPoint]
    var onDark = false
    var minimal = false

    var body: some View {
        let line = onDark ? Color.white : Brand.glow
        Chart(Array(points.enumerated()), id: \.offset) { i, p in
            AreaMark(x: .value("날", i), y: .value("건수", p.value))
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [line.opacity(0.35), line.opacity(0)],
                                                startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("날", i), y: .value("건수", p.value))
                .interpolationMethod(.monotone)
                .foregroundStyle(line)
                .lineStyle(StrokeStyle(lineWidth: minimal ? 2 : 2.5, lineCap: .round))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
    }
}

struct TopicDetail: View {
    @EnvironmentObject private var model: AppModel
    let topic: Topic

    private var related: [TrendItem] {
        guard let f = model.snapshot.feed else { return [] }
        let all = (f.github ?? []) + (f.hackernews ?? []) + (f.hfModels ?? []) + (f.papers ?? [])
        return all.filter { $0.topics?.contains(topic.id) == true }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Card {
                    HStack(alignment: .lastTextBaseline) {
                        Text("최근 \(topic.series.count)일").font(.system(size: 14, weight: .bold)).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(topic.today)").font(.system(size: 30, weight: .heavy, design: .rounded))
                        Text("건").font(.system(size: 14, weight: .bold)).foregroundStyle(.secondary)
                    }
                    Chart(topic.series, id: \.date) { p in
                        BarMark(x: .value("날짜", shortDate(p.date)), y: .value("건수", p.value))
                            .foregroundStyle(Brand.glow.gradient)
                            .cornerRadius(6)
                    }
                    .frame(height: 180)
                }
                SectionTitle(title: "오늘 이 주제로 잡힌 것", count: related.count)
                if related.isEmpty {
                    EmptyCard(symbol: "tray", title: "오늘은 없어요", message: "지난날의 항목은 따로 보관하지 않아요.")
                } else {
                    Card(padding: 6) {
                        VStack(spacing: 0) {
                            ForEach(Array(related.enumerated()), id: \.element.id) { i, item in
                                Button { model.show(item) } label: { TrendRow(rank: i + 1, item: item) }
                                    .buttonStyle(PressableStyle())
                                if i < related.count - 1 { Divider().padding(.leading, 62) }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 40)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(topic.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func shortDate(_ s: String) -> String {
        let p = s.split(separator: "-")
        return p.count == 3 ? "\(Int(p[1]) ?? 0)/\(Int(p[2]) ?? 0)" : s
    }
}
