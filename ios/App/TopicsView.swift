import Charts
import SwiftUI

struct TopicsView: View {
    @EnvironmentObject private var model: AppModel

    private var feed: Feed? { model.snapshot.feed }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    UpdatedLine()
                    if let feed, !feed.topics.isEmpty {
                        if (feed.historyDays ?? 1) < 3 {
                            Card {
                                Label("추세를 쌓는 중", systemImage: "hourglass")
                                    .font(.subheadline.weight(.semibold))
                                Text("기록이 \(feed.historyDays ?? 1)일치예요. 3일이 넘으면 평소보다 늘어난 주제가 위로 올라와요. 지금은 오늘 많이 나온 순서예요.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        Card {
                            ForEach(Array(feed.topics.enumerated()), id: \.element.id) { i, t in
                                NavigationLink(value: t) { TopicRow(topic: t) }
                                    .buttonStyle(.plain)
                                if i < feed.topics.count - 1 { Divider() }
                            }
                        }
                        Text("GitHub Trending, Hacker News, Hugging Face 모델·논문에 올라온 항목 가운데 주제 낱말이 들어간 개수를 세요. 세 시간마다 다시 셉니다.")
                            .font(.caption).foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    } else {
                        EmptyCard(title: "받은 추세가 없어요", message: "아래로 당겨 다시 받아 보세요.")
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("추세")
            .navigationDestination(for: Topic.self) { TopicDetail(topic: $0) }
            .refreshable { await model.refresh() }
        }
    }
}

struct TopicRow: View {
    let topic: Topic

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(topic.name).font(.subheadline.weight(.semibold))
                Text(changeText).font(.caption.monospacedDigit()).foregroundStyle(changeColor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Sparkline(points: topic.series)
                .frame(width: 84, height: 28)
            Text("\(topic.today)")
                .font(.system(.body, design: .rounded).weight(.bold).monospacedDigit())
                .frame(width: 32, alignment: .trailing)
            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
        }
        .frame(height: 48)
        .contentShape(Rectangle())
    }

    private var changeText: String {
        guard let c = topic.change, let avg = topic.average else { return "오늘 \(topic.today)건" }
        let sign = c > 0 ? "▲" : (c < 0 ? "▼" : "—")
        return "\(sign) 평소 \(String(format: "%.1f", avg))건보다 \(String(format: "%.1f", abs(c)))"
    }

    private var changeColor: Color {
        guard let c = topic.change else { return .secondary }
        return c > 0.5 ? .accentColor : .secondary
    }
}

struct Sparkline: View {
    let points: [TopicPoint]
    var body: some View {
        if points.count < 2 {
            Capsule().fill(.quaternary).frame(height: 3)
        } else {
            Chart(Array(points.enumerated()), id: \.offset) { i, p in
                LineMark(x: .value("날", i), y: .value("건수", p.value))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Color.accentColor)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
        }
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
                    Text("최근 \(topic.series.count)일").font(.subheadline.weight(.semibold))
                    Chart(topic.series, id: \.date) { p in
                        BarMark(x: .value("날짜", String(p.date.suffix(5))), y: .value("건수", p.value))
                            .foregroundStyle(Color.accentColor.gradient)
                            .cornerRadius(4)
                    }
                    .frame(height: 180)
                }
                SectionTitle(title: "오늘 이 주제로 잡힌 것", caption: "\(related.count)건")
                if related.isEmpty {
                    EmptyCard(title: "오늘은 없어요", message: "다른 날의 항목은 따로 보관하지 않아요.")
                } else {
                    Card {
                        ForEach(Array(related.enumerated()), id: \.element.id) { i, item in
                            Button { model.open(item.url) } label: { TrendRow(rank: i + 1, item: item) }
                                .buttonStyle(.plain)
                            if i < related.count - 1 { Divider() }
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 32)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(topic.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
