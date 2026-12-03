import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var model: AppModel
    @State private var pick: BriefingPick?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ScreenHeader(title: "오늘의 기술", subtitle: dateLine)
                    if let b = model.snapshot.briefing {
                        HeadlineCard(briefing: b).appearIn(0)

                        if !b.tryNow.isEmpty {
                            SectionTitle(title: "바로 써 볼 만함", count: b.tryNow.count,
                                         caption: "오늘 설치하거나 적용해 볼 수 있는 것")
                            PickCarousel(picks: b.tryNow) { pick = $0 }
                                .appearIn(1)
                        }
                        if !b.watch.isEmpty {
                            SectionTitle(title: "지켜볼 만함", count: b.watch.count,
                                         caption: "방향은 중요하지만 아직 이른 것")
                            NoteList(notes: b.watch).appearIn(2)
                        }
                        if !b.reference.isEmpty {
                            SectionTitle(title: "참고", count: b.reference.count)
                            NoteList(notes: b.reference).appearIn(3)
                        }
                        if let u = b.unchecked, !u.isEmpty {
                            UncheckedNote(lines: u).padding(.top, 18)
                        }
                    } else if model.loading {
                        SkeletonList(rows: 4)
                    } else {
                        EmptyCard(symbol: "sun.max", title: "아직 오늘 브리핑이 없어요",
                                  message: "매일 아침 9시쯤 정리돼 올라와요.\n그 전에는 '지금 뜨는' 탭을 보세요.")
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
            .sheet(item: $pick) { PickDetail(pick: $0).environmentObject(model) }
        }
    }

    private var dateLine: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 EEEE"
        return f.string(from: Date())
    }
}

// MARK: - 오늘의 세 줄 (화면의 주인공)

struct HeadlineCard: View {
    let briefing: Briefing

    var body: some View {
        BrandCard {
            HStack {
                Label("오늘의 세 줄", systemImage: "sun.max.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Brand.soft)
                Spacer()
                if let d = briefing.date {
                    Text(d).font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            ForEach(Array(briefing.headline.enumerated()), id: \.offset) { i, line in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(Brand.deep)
                        .frame(width: 24, height: 24)
                        .background(Brand.soft, in: Circle())
                    Text(line)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - 바로 써 볼 만함: 옆으로 넘겨 보는 같은 높이 카드

struct PickCarousel: View {
    let picks: [BriefingPick]
    let onOpen: (BriefingPick) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(picks) { p in
                    Button { onOpen(p) } label: { PickCard(pick: p) }
                        .buttonStyle(PressableStyle())
                        .containerRelativeFrame(.horizontal) { w, _ in w * 0.84 }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }
}

struct PickCard: View {
    let pick: BriefingPick

    var body: some View {
        Card {
            HStack(spacing: 10) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Brand.glow.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(pick.name)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            Text(pick.summary)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.8))
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .topLeading)
            Text(pick.what ?? "")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
            HStack {
                if pick.tryIt != nil {
                    Label("해 보기", systemImage: "terminal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Brand.glow)
                }
                Spacer()
                Text("자세히")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

struct PickDetail: View {
    let pick: BriefingPick
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pick.name).font(.system(size: 26, weight: .heavy))
                        Text(pick.summary).font(.system(size: 16, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    if let w = pick.what {
                        DetailBlock(title: "무엇", text: w)
                    }
                    if let t = pick.tryIt {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("해 보기").font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary)
                            Text(t)
                                .font(.system(size: 14, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundStyle(.white)
                                .background(Brand.deep, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    if let n = pick.note { Text(n).font(.footnote).foregroundStyle(.secondary) }
                    LinkRow(links: pick.links)
                }
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

struct DetailBlock: View {
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary)
            Text(text).font(.system(size: 16)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 지켜볼 만함·참고: 접힌 한 줄, 누르면 펼침

struct NoteList: View {
    let notes: [BriefingNote]
    @State private var open: String?

    var body: some View {
        Card(padding: 6) {
            VStack(spacing: 0) {
                ForEach(Array(notes.enumerated()), id: \.element.id) { i, n in
                    NoteRow(note: n, isOpen: open == n.id) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            open = (open == n.id) ? nil : n.id
                        }
                    }
                    if i < notes.count - 1 { Divider().padding(.leading, 14) }
                }
            }
        }
    }
}

struct NoteRow: View {
    let note: BriefingNote
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: toggle) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(note.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(isOpen ? nil : 1)
                        if !isOpen {
                            Text(note.text).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen {
                Text(note.text)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                LinkRow(links: note.links)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
    }
}

struct UncheckedNote: View {
    let lines: [String]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                    Text("확인하지 못한 출처 \(lines.count)곳")
                    Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 180 : 0))
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            if open {
                ForEach(lines, id: \.self) {
                    Text("· " + $0).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
