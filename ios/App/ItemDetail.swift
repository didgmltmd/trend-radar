import SwiftUI

// MARK: - 저장함 (이 기기에만 보관)

struct SavedItem: Codable, Identifiable, Hashable {
    var item: TrendItem
    var explanation: Explanation?
    var savedAt: Date
    var id: String { item.id }
}

@MainActor
final class Bookmarks: ObservableObject {
    @Published private(set) var items: [SavedItem] = []
    private let key = "saved-items-v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([SavedItem].self, from: data) {
            items = list
        }
    }

    func contains(_ item: TrendItem) -> Bool { items.contains { $0.id == item.id } }

    func toggle(_ item: TrendItem, explanation: Explanation?) {
        if let i = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: i)
        } else {
            items.insert(SavedItem(item: item, explanation: explanation, savedAt: Date()), at: 0)
        }
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - 기술 설명 화면

struct ItemDetail: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.dismiss) private var dismiss
    let item: TrendItem
    var saved: Explanation? = nil

    private var ex: Explanation? { model.snapshot.explanation(item) ?? saved }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if let ex {
                        ExplainBlock(symbol: "questionmark.circle.fill", title: "무엇인가요", text: ex.what)
                        if let v = ex.whyGood { ExplainBlock(symbol: "hand.thumbsup.fill", title: "무엇이 좋은가요", text: v) }
                        if let v = ex.whyHot { ExplainBlock(symbol: "flame.fill", title: "왜 지금 반응이 좋은가요", text: v) }
                        if let uses = ex.useCases, !uses.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                BlockTitle(symbol: "wrench.and.screwdriver.fill", title: "어디에 쓰나요")
                                ForEach(uses, id: \.self) { u in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Circle().fill(Brand.glow).frame(width: 5, height: 5).offset(y: -3)
                                        Text(u).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                        if let v = ex.vsBefore { ExplainBlock(symbol: "arrow.left.arrow.right", title: "전에 비해 나은 점", text: v) }
                        if let t = ex.tryIt {
                            VStack(alignment: .leading, spacing: 8) {
                                BlockTitle(symbol: "terminal.fill", title: "해 보기")
                                Text(t)
                                    .font(.system(size: 14, design: .monospaced))
                                    .textSelection(.enabled)
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .foregroundStyle(.white)
                                    .background(Brand.deep, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                        Text("원문을 읽고 정리한 설명이에요. 원문으로 알 수 없는 칸은 비워 둬요.")
                            .font(.caption).foregroundStyle(.tertiary)
                    } else {
                        Card {
                            Label("아직 설명을 만드는 중이에요", systemImage: "hourglass")
                                .font(.system(size: 15, weight: .semibold))
                            Text(ItemText.oneLine(item, model.snapshot))
                                .font(.system(size: 15)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) { actions }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SourceBadge(source: item.source, size: 30)
                Text(SourceStyle.label(item.source)).font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                if let m = item.metric, !m.isEmpty { MetricPill(text: m) }
            }
            Text(ex?.name ?? ItemText.title(item))
                .font(.system(size: 28, weight: .heavy))
                .fixedSize(horizontal: false, vertical: true)
            if let one = ex?.oneLine {
                Text(one).font(.system(size: 17, weight: .semibold)).foregroundStyle(Brand.glow)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if item.title != (ex?.name ?? ItemText.title(item)) {
                Text(item.title).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    bookmarks.toggle(item, explanation: ex)
                }
            } label: {
                Label(bookmarks.contains(item) ? "저장됨" : "나중에 보기",
                      systemImage: bookmarks.contains(item) ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 16, weight: .bold))
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .foregroundStyle(Brand.glow)
                    .background(Brand.glow.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            Button { model.open(item.url) } label: {
                Label("원문 보기", systemImage: "arrow.up.right")
                    .font(.system(size: 16, weight: .bold))
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .foregroundStyle(.white)
                    .background(Brand.glow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

struct BlockTitle: View {
    let symbol: String
    let title: String
    var body: some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.secondary)
    }
}

struct ExplainBlock: View {
    let symbol: String
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BlockTitle(symbol: symbol, title: title)
            Text(text).font(.system(size: 16)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 새로 나온 (GeekNews·공식 발표·Product Hunt·Lobsters)

struct FreshView: View {
    @EnvironmentObject private var model: AppModel

    private var items: [TrendItem] { model.snapshot.feed?.fresh ?? [] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ScreenHeader(title: "새로 나온", subtitle: "GeekNews · 회사 공식 발표 · Product Hunt · Lobsters의 최근 이틀")
                    if items.isEmpty {
                        if model.loading { SkeletonList() } else {
                            EmptyCard(symbol: "newspaper", title: "새 글이 아직 없어요", message: "아래로 당겨 다시 받아 보세요.")
                        }
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                                Button { model.show(item) } label: { FreshCard(item: item) }
                                    .buttonStyle(PressableStyle())
                                    .appearIn(i)
                            }
                        }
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
}

struct FreshCard: View {
    @EnvironmentObject private var model: AppModel
    let item: TrendItem

    var body: some View {
        Card {
            HStack(spacing: 8) {
                SourceBadge(source: item.source, size: 24)
                Text(item.publisher ?? SourceStyle.label(item.source))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(TimeText.relative(item.publishedAt)).font(.system(size: 12)).foregroundStyle(.tertiary)
            }
            Text(item.title)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Text(ItemText.oneLine(item, model.snapshot))
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
    }
}

// MARK: - 저장함

struct SavedView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ScreenHeader(title: "저장함", subtitle: "나중에 다시 볼 기술을 모아 둬요")
                    if bookmarks.items.isEmpty {
                        EmptyCard(symbol: "bookmark", title: "저장한 기술이 없어요",
                                  message: "기술 설명 아래의 '나중에 보기'를 누르면 여기 모여요.")
                    } else {
                        Card(padding: 6) {
                            VStack(spacing: 0) {
                                ForEach(Array(bookmarks.items.enumerated()), id: \.element.id) { i, s in
                                    Button { model.show(s.item, saved: s.explanation) } label: {
                                        HStack(spacing: 12) {
                                            SourceBadge(source: s.item.source, size: 34)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(s.explanation?.name ?? ItemText.title(s.item))
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundStyle(.primary).lineLimit(1)
                                                Text(s.explanation?.oneLine ?? ItemText.detail(s.item))
                                                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                                            }
                                            Spacer(minLength: 6)
                                            Text(s.savedAt, format: .dateTime.month().day())
                                                .font(.system(size: 12)).foregroundStyle(.tertiary)
                                        }
                                        .frame(height: 60)
                                        .padding(.horizontal, 10)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(PressableStyle())
                                    if i < bookmarks.items.count - 1 { Divider().padding(.leading, 56) }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 40)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
