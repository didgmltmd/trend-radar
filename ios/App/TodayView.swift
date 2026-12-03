import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    UpdatedLine()
                    if let b = model.snapshot.briefing {
                        HeadlineCard(briefing: b)
                        if !b.tryNow.isEmpty {
                            SectionTitle(title: "바로 써 볼 만함", caption: "오늘 설치하거나 적용해 볼 수 있는 것")
                            ForEach(b.tryNow) { PickCard(pick: $0) }
                        }
                        if !b.watch.isEmpty {
                            SectionTitle(title: "지켜볼 만함", caption: "방향은 중요하지만 아직 이르거나 간접적인 것")
                            NotesCard(notes: b.watch)
                        }
                        if !b.reference.isEmpty {
                            SectionTitle(title: "참고")
                            NotesCard(notes: b.reference)
                        }
                        if let u = b.unchecked, !u.isEmpty {
                            SectionTitle(title: "확인 못 한 출처")
                            Card {
                                ForEach(u, id: \.self) { line in
                                    Text(line).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } else {
                        EmptyCard(title: "아직 오늘 브리핑이 없어요",
                                  message: "브리핑은 매일 아침 9시쯤 정리돼 올라와요. 그 전에는 '지금 뜨는' 탭을 보세요.")
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("오늘의 기술")
            .refreshable { await model.refresh() }
        }
    }
}

struct HeadlineCard: View {
    let briefing: Briefing

    var body: some View {
        Card {
            HStack {
                Text("오늘의 세 줄").font(.headline)
                Spacer()
                if let d = briefing.date {
                    Text(d).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            ForEach(Array(briefing.headline.enumerated()), id: \.offset) { i, line in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(i + 1)")
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .foregroundStyle(.tint)
                        .frame(width: 16, alignment: .leading)
                    Text(line)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
        }
    }
}

struct PickCard: View {
    let pick: BriefingPick

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(pick.name).font(.headline)
                if !pick.summary.isEmpty {
                    Text(pick.summary).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if let what = pick.what {
                Text(what).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            if let t = pick.tryIt {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "terminal.fill").font(.caption).foregroundStyle(.tint)
                    Text(t).font(.footnote.monospaced()).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            LinkRow(links: pick.links)
        }
    }
}

struct NotesCard: View {
    let notes: [BriefingNote]

    var body: some View {
        Card {
            ForEach(Array(notes.enumerated()), id: \.element.id) { i, n in
                VStack(alignment: .leading, spacing: 6) {
                    Text(n.name).font(.subheadline.weight(.bold))
                    Text(n.text).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    LinkRow(links: n.links)
                }
                if i < notes.count - 1 { Divider().padding(.vertical, 4) }
            }
        }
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
