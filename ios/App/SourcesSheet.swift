import SwiftUI

// 출처 상태 시트(명세 D-6). RootView의 단 하나뿐인 시트(RootSheet.sources)에서 띄운다(.presentationDetents는 RootView가 붙임).
// 묶음 셋(소식·설명·브리핑) + 맨 아래 [다시 받기]. sources[].error와 briefing.unchecked 원문은 보여 주지 않는다.
// 시트 안의 NavigationStack은 제목 막대용이다(시트는 TabView 위에 뜨므로 스택 중첩이 아님).
// 개편 v3(작업자 B, 구조 유지): 출처 목록은 둥근 면(모서리 20) 안에 출처 타일과 함께, '다시 받기'는 accentSoft 알약 + 눌림(PressScale).

struct SourcesSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var rowMinHeight: CGFloat = 52
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 52

    var body: some View {
        NavigationStack {
            ScrollView {
                content(now: Date())
            }
            .screenChrome()
            .navigationTitle("출처 상태")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func content(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // 소식
            groupTitle("소식")
            feedCaption(now: now)
            if let sources = model.snapshot.feed?.sources, !sources.isEmpty {
                VStack(spacing: 0) {
                    ForEach(sources.indices, id: \.self) { i in
                        if i > 0 { Hairline().padding(.leading, 32 + Space.m) }
                        sourceRow(sources[i])
                    }
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.xs)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .padding(.top, Space.s)
            }

            // 설명
            groupTitle("설명")
                .padding(.top, Space.xl)
            explainLines(now: now)

            // 브리핑
            groupTitle("브리핑")
                .padding(.top, Space.xl)
            briefingLines

            // 다시 받기
            Button {
                Task { await model.refresh(force: true) }
            } label: {
                HStack(spacing: Space.s) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .bold))
                        .accessibilityHidden(true)
                    Text("다시 받기")
                        .lineLimit(1)
                }
                .font(Typo.rowMain)
                .foregroundStyle(model.loading ? Palette.inkDisabled : Palette.accent)
                .frame(maxWidth: .infinity, minHeight: buttonHeight)
                .background(model.loading ? Palette.surface : Palette.accentSoft, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(PressScale(scale: 0.97, pressedTint: false))
            .disabled(model.loading)
            .padding(.top, Space.xl)
        }
        .screenGutter()
        .padding(.top, Space.s)
        .padding(.bottom, Space.xl)
    }

    // MARK: 묶음 머리·줄

    private func groupTitle(_ title: String) -> some View {
        Text(title)
            .font(Typo.rowMain)
            .foregroundStyle(Palette.ink)
            .padding(.bottom, Space.xs)
            .accessibilityAddTraits(.isHeader)
    }

    /// 한 줄 설명(meta). 경고면 warning + 기호(색만으로 뜻을 전하지 않음).
    private func line(_ text: String, warning: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            if warning {
                Image(systemName: "exclamationmark.circle.fill")
                    .accessibilityHidden(true)
            }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Typo.meta)
        .foregroundStyle(warning ? Palette.warning : Palette.ink3)
        .padding(.top, 2)
    }

    /// 출처 한 줄: 출처 타일 32 + 이름(body ink) | "35개"(meta ink2) 또는 경고 기호 + "받지 못했어요"(warning). 최소 52.
    private func sourceRow(_ source: SourceStatus) -> some View {
        HStack(spacing: Space.m) {
            NewsSourceTile(source: source.id, size: 32)
            Text(Self.name(of: source))
                .font(Typo.body)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            Spacer(minLength: Space.s)
            if source.ok {
                Text("\(source.count)개")
                    .font(Typo.meta)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(1)
            } else {
                HStack(spacing: Space.xs) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .accessibilityHidden(true)
                    Text("받지 못했어요")
                        .lineLimit(1)
                }
                .font(Typo.meta)
                .foregroundStyle(Palette.warning)
            }
        }
        .frame(minHeight: rowMinHeight)
        .accessibilityElement(children: .combine)
    }

    // MARK: 소식

    /// "오전 9:13에 모았어요 · 3시간마다 모아요". 이번 받기가 실패했으면 상태 줄과 같은 경고 문장.
    @ViewBuilder
    private func feedCaption(now: Date) -> some View {
        let snapshot = model.snapshot
        if let feed = snapshot.feed {
            if snapshot.failed || snapshot.feedFailure != nil {
                line(Freshness(snapshot: snapshot, loading: false, now: now).text(now: now), warning: true)
            } else if let generated = TimeText.date(feed.generatedAt) {
                line("\(TimeText.clock(generated, now: now))에 모았어요 · 3시간마다 모아요")
            } else {
                line("3시간마다 모아요")
            }
        } else if model.loading || !model.refreshedThisLaunch {
            line("소식 받는 중")
        } else if snapshot.feedFailure == .offline {
            line("인터넷에 연결되지 않았어요", warning: true)
        } else {
            line("소식을 받지 못했어요", warning: true)
        }
    }

    /// 출처 이름은 칩·줄과 같은 이름(용어집). 모르는 출처는 서버 이름.
    private static func name(of source: SourceStatus) -> String {
        SourceStyle.all.contains(source.id) ? SourceStyle.label(source.id) : source.name
    }

    // MARK: 설명

    /// "오전 7:30에 정리한 설명 210개" / 실패면 "설명을 받지 못했어요"
    @ViewBuilder
    private func explainLines(now: Date) -> some View {
        let snapshot = model.snapshot
        if let explain = snapshot.explain {
            if let updated = TimeText.date(explain.updatedAt) {
                line("\(TimeText.clock(updated, now: now))에 정리한 설명 \(explain.items.count)개")
            } else {
                line("정리한 설명 \(explain.items.count)개")
            }
        }
        if snapshot.explainFailure != nil {
            line("설명을 받지 못했어요", warning: true)
        } else if snapshot.explain == nil, model.loading {
            line("설명 붙이는 중")
        }
    }

    // MARK: 브리핑

    /// "12월 6일 브리핑" / 받기 실패면 "브리핑을 받지 못했어요"(404면 "아직 올라온 브리핑이 없어요")
    @ViewBuilder
    private var briefingLines: some View {
        let snapshot = model.snapshot
        if let briefing = snapshot.briefing {
            if let date = Clean.text(briefing.date) {
                line("\(TimeText.monthDay(date)) 브리핑")
            } else {
                line("아침 브리핑")
            }
        }
        if let failure = snapshot.briefingFailure {
            if failure == .notFound, snapshot.briefing == nil {
                line("아직 올라온 브리핑이 없어요")
            } else {
                line("브리핑을 받지 못했어요", warning: true)
            }
        } else if snapshot.briefing == nil, model.loading {
            line("아침 브리핑을 받는 중이에요")
        }
    }
}
