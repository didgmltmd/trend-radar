import SwiftUI

// 넘겨 보기(몰입 모드, 개편 v3 I7, 작업자 B 전용 파일).
// 소식 머리의 '넘겨 보기' 버튼 → 지금 구간·칩의 목록을 한 화면에 한 기술씩 세로로 넘긴다(릴스 문법).
// - 남색 바탕(brandNavy) + 오른쪽 위에 은은한 레이더 원(배경은 넘겨도 제자리, 장만 미끄러짐)
// - 장 = 출처 타일·출처 이름·상태 → 큰 이름 → 한국어 한 줄 → 설명(explain.what) → 지표 3칸(굴러가는 숫자) → 아래 '자세히 보기'·저장·원문
// - 두 번 탭하면 저장(가운데 큰 북마크가 커졌다 사라짐 + 성공 햅틱), 위 막대를 아래로 끌거나 첫 장에서 더 당기면 닫힘, 닫기 버튼
// - 오른쪽 얇은 진행 표시(12장까지 점, 그보다 많으면 막대)
// - iOS 17: ScrollView(.vertical) + .scrollTargetBehavior(.paging) + containerRelativeFrame
// - 움직임 줄이기: 북마크는 커지지 않고 페이드만, 글은 떠오르지 않고 페이드(staggerIn)
// 밖으로 나가는 이동('자세히 보기'·X 글 원문)은 덮개가 닫힌 뒤 소식 화면이 한다(ReelExit). 시트 위에 시트를 띄우지 않으려고
// 원문(웹)은 이 덮개 안의 사파리 시트로 연다.

/// 넘겨 볼 한 장
struct ReelPage: Identifiable {
    enum Kind {
        case item(TrendItem, Explanation?, ItemStatus?)
        case post(XPost)
    }

    let kind: Kind

    var id: String {
        switch kind {
        case .item(let item, _, _): return "item|" + item.id
        case .post(let post): return "x|" + post.id
        }
    }
}

/// 덮개를 연 한 번(목록은 연 순간의 것으로 고정: 보는 동안 새로 받아도 장이 바뀌지 않게)
struct ReelSession: Identifiable {
    let id = UUID()
    let pages: [ReelPage]
    let title: String
    let scope: PagingScope?
}

/// 덮개가 닫힌 뒤 할 일
enum ReelExit {
    case open(Route)
    case openURL(String)
}

private struct ReelLink: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct NewsReelView: View {
    let session: ReelSession
    /// 닫히기 직전에 부른다(닫힌 뒤 할 일을 소식 화면에 맡김)
    let finish: (ReelExit?) -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bookmarks: Bookmarks
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: String?
    @State private var burstTick = 0
    @State private var saveTick = 0
    @State private var unsaveTick = 0
    @State private var pull: CGFloat = 0
    @State private var closing = false
    @State private var link: ReelLink?

    private var pages: [ReelPage] { session.pages }

    private var index: Int {
        guard let position else { return 0 }
        return pages.firstIndex { $0.id == position } ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            ZStack {
                backdrop(geo.size)
                pager(insets)
                chrome
                burst
            }
        }
        .background(Palette.brandNavy.ignoresSafeArea())
        .offset(y: pull)
        .statusBarHidden()
        .sensoryFeedback(.success, trigger: saveTick)
        .sensoryFeedback(.impact(weight: .light), trigger: unsaveTick)
        .sheet(item: $link) { link in
            SafariView(url: link.url)
                .ignoresSafeArea()
        }
        .onAppear {
            if position == nil { position = pages.first?.id }
        }
    }

    // MARK: 바탕

    /// 오른쪽 위에 걸친 큰 레이더 원(은은하게). 넘겨도 제자리라 장이 그 위로 미끄러진다.
    private func backdrop(_ size: CGSize) -> some View {
        RadarScope(size: max(size.width, 320) * 1.3, tint: Palette.onBrandAccent, ringOpacity: 0.14, sweepOpacity: 0.14)
            .position(x: size.width * 0.82, y: size.height * 0.22)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }

    // MARK: 장 넘기기

    private func pager(_ insets: EdgeInsets) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(pages) { page in
                    ReelPageView(page: page,
                                 insets: insets,
                                 saved: isSaved(page),
                                 onDetail: { openDetail(page) },
                                 onSave: { toggleSave(page, fromDoubleTap: false) },
                                 onOriginal: { openOriginal(page) },
                                 onDoubleTap: { toggleSave(page, fromDoubleTap: true) })
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(page.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $position)
        .ignoresSafeArea()
        .modifier(ReelPullToClose(atFirst: index == 0) { close(nil) })
    }

    // MARK: 위 막대·진행 표시

    /// 위 막대(닫기 · 구간 이름 · 몇 번째) — 아래로 끌면 덮개가 따라 내려오고 놓으면 닫힘. 오른쪽 가운데 진행 표시.
    private var chrome: some View {
        ZStack {
            VStack(spacing: 0) {
                HStack(spacing: Space.m) {
                    Button {
                        close(nil)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                            .hitArea(vertical: 4, horizontal: 4)
                    }
                    .buttonStyle(PressScale(scale: 0.92, pressedTint: false))
                    .accessibilityLabel("닫기")

                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.title)
                            .font(Typo.eyebrowStrong)
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                        Text("\(index + 1) / \(pages.count)")
                            .font(Typo.meta)
                            .foregroundStyle(Color.white.opacity(0.6))
                            .contentTransition(.numericText(value: Double(index)))
                            .animation(reduceMotion ? Motion.fade : Motion.select, value: index)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Space.gutter)
                .frame(height: 52)
                .contentShape(Rectangle())
                .gesture(pullGesture)
                Spacer(minLength: 0)
            }
            HStack {
                Spacer(minLength: 0)
                ReelProgress(count: pages.count, index: index)
                    .padding(.trailing, 10)
            }
            .allowsHitTesting(false)
        }
    }

    /// 위 막대를 아래로 끌기: 덮개가 손을 따라오고, 120 넘게 끌거나 빠르게 던지면 닫힌다.
    private var pullGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                pull = max(0, value.translation.height)
            }
            .onEnded { value in
                if value.translation.height > 120 || value.predictedEndTranslation.height > 280 {
                    close(nil)
                } else {
                    withAnimation(reduceMotion ? Motion.fade : Motion.slide) {
                        pull = 0
                    }
                }
            }
    }

    // MARK: 두 번 탭 북마크

    private struct BurstValues {
        var scale: CGFloat = 0.5
        var opacity: Double = 0
    }

    /// 가운데 큰 북마크: 커졌다가 사라진다(움직임 줄이기면 크기 그대로 페이드만)
    private var burst: some View {
        let grow: CGFloat = reduceMotion ? 1 : 1.14
        let start: CGFloat = reduceMotion ? 1 : 0.5
        let end: CGFloat = reduceMotion ? 1 : 1.3
        return Image(systemName: "bookmark.fill")
            .font(.system(size: 92, weight: .bold))
            .foregroundStyle(Color.white)
            .keyframeAnimator(initialValue: BurstValues(), trigger: burstTick) { content, value in
                content
                    .scaleEffect(value.scale)
                    .opacity(value.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    LinearKeyframe(start, duration: 0.01)
                    SpringKeyframe(grow, duration: 0.3, spring: .bouncy)
                    SpringKeyframe(1.0, duration: 0.16)
                    LinearKeyframe(1.0, duration: 0.28)
                    CubicKeyframe(end, duration: 0.2)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: 0.08)
                    LinearKeyframe(1, duration: 0.67)
                    LinearKeyframe(0, duration: 0.2)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: 동작

    private func isSaved(_ page: ReelPage) -> Bool {
        guard case .item(let item, _, _) = page.kind else { return false }
        return bookmarks.contains(id: item.id)
    }

    /// 저장 버튼은 저장 ↔ 저장 취소, 두 번 탭은 저장만(이미 저장했으면 북마크만 다시 보임)
    private func toggleSave(_ page: ReelPage, fromDoubleTap: Bool) {
        guard case .item(let item, let ex, _) = page.kind else { return }
        let saved = bookmarks.contains(id: item.id)
        if fromDoubleTap {
            burstTick += 1
            guard !saved else { return }
        }
        bookmarks.toggle(Bookmarks.entry(item: item, ex: ex, snapshot: model.snapshot))
        if saved {
            unsaveTick += 1
        } else {
            saveTick += 1
        }
    }

    private func openDetail(_ page: ReelPage) {
        switch page.kind {
        case .item(let item, let ex, _):
            close(.open(.item(ItemRef(item: item, ex: ex, scope: session.scope))))
        case .post(let post):
            close(.open(.xPost(XPostRef(post: post))))
        }
    }

    /// 원문: X 글 주소면 덮개를 닫고 앱 안 X 글 화면, 그 밖은 덮개 안 사파리
    private func openOriginal(_ page: ReelPage) {
        guard case .item(let item, _, _) = page.kind, let url = LinkRouting.webURL(item.url) else { return }
        switch LinkRouting.destination(url) {
        case .inApp:
            link = ReelLink(url: url)
        case .xPost:
            close(.openURL(item.url))
        }
    }

    private func close(_ exit: ReelExit?) {
        guard !closing else { return }
        closing = true
        finish(exit)
        dismiss()
    }
}

// MARK: - 첫 장에서 더 당겨 닫기

/// iOS 18: 스크롤 위치가 맨 위보다 88 넘게 당겨지면 닫는다. iOS 17: 첫 장에서 아래로 100 넘게 끌고 놓으면 닫는다.
private struct ReelPullToClose: ViewModifier {
    let atFirst: Bool
    let close: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top < -88
                } action: { _, pulled in
                    if pulled { close() }
                }
        } else {
            content
                .simultaneousGesture(
                    DragGesture(minimumDistance: 20)
                        .onEnded { value in
                            let h = value.translation.height
                            if atFirst, h > 100, abs(value.translation.width) < h { close() }
                        }
                )
        }
    }
}

// MARK: - 진행 표시

/// 오른쪽 얇은 진행 표시. 12장까지는 점(지금 장은 길쭉), 그보다 많으면 얇은 막대 안에서 손잡이가 움직인다.
private struct ReelProgress: View {
    let count: Int
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let trackHeight: CGFloat = 132

    var body: some View {
        Group {
            if count <= 1 {
                EmptyView()
            } else if count <= 12 {
                VStack(spacing: 5) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule()
                            .fill(Color.white.opacity(i == index ? 0.95 : 0.28))
                            .frame(width: 3, height: i == index ? 16 : 6)
                    }
                }
            } else {
                let thumb = max(12, Self.trackHeight / CGFloat(count))
                let travel = Self.trackHeight - thumb
                ZStack(alignment: .top) {
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 3, height: Self.trackHeight)
                    Capsule()
                        .fill(Color.white.opacity(0.95))
                        .frame(width: 3, height: thumb)
                        .offset(y: travel * CGFloat(index) / CGFloat(max(count - 1, 1)))
                }
            }
        }
        .animation(reduceMotion ? Motion.fade : Motion.slide, value: index)
        .accessibilityHidden(true)
    }
}

// MARK: - 한 장

private struct ReelPageView: View {
    let page: ReelPage
    let insets: EdgeInsets
    let saved: Bool
    let onDetail: () -> Void
    let onSave: () -> Void
    let onOriginal: () -> Void
    let onDoubleTap: () -> Void
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 52

    /// 남색 위 신호색·강조색(다크 값)
    private let signal = Palette.color(.signal, .dark)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 내용은 아래 버튼 바로 위에 모은다(릴스처럼 엄지 가까이). 위쪽 빈 곳에는 레이더 원이 보인다.
            Spacer(minLength: 0)
            content
            actions
                .padding(.top, Space.xxl)
                .staggerIn(5)
        }
        .padding(.leading, Space.xl)
        .padding(.trailing, Space.xxl)
        .padding(.top, insets.top + 60)
        .padding(.bottom, insets.bottom + Space.l)
        .frame(maxWidth: 560, maxHeight: .infinity, alignment: .leading)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onDoubleTap)
        .accessibilityElement(children: .contain)
    }

    // MARK: 내용

    @ViewBuilder
    private var content: some View {
        switch page.kind {
        case .item(let item, let ex, let status):
            itemContent(item, ex, status)
        case .post(let post):
            postContent(post)
        }
    }

    private func itemContent(_ item: TrendItem, _ ex: Explanation?, _ status: ItemStatus?) -> some View {
        let name = ItemText.name(item, ex)
        let main = ItemText.main(item, ex)
        let stats = MetricText.stats(item, status: status)
        return VStack(alignment: .leading, spacing: 0) {
            sourceRow(item.source, label: SourceStyle.label(item.source, publisher: item.publisher), status: status)
                .staggerIn(0)
            Text(name)
                .font(.system(.largeTitle, weight: .bold))
                .foregroundStyle(Color.white)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .padding(.top, Space.l)
                .accessibilityAddTraits(.isHeader)
                .staggerIn(1)
            if main != name {
                Text(main)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.s)
                    .staggerIn(2)
            }
            if let what = Clean.text(ex?.what) {
                Text(what)
                    .font(Typo.body)
                    .foregroundStyle(Color.white.opacity(0.64))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.m)
                    .staggerIn(3)
            }
            if !stats.isEmpty {
                statRow(stats)
                    .padding(.top, Space.xl)
                    .staggerIn(4)
            }
        }
    }

    private func postContent(_ post: XPost) -> some View {
        let summary = XText.summary(post)
        var stats: [StatCell] = []
        if let likes = post.likes {
            stats.append(StatCell(value: NumberText.grouped(likes), caption: "좋아요", emphasized: false))
        }
        if let reposts = post.reposts {
            stats.append(StatCell(value: NumberText.grouped(reposts), caption: "리포스트", emphasized: false))
        }
        let time = TimeText.relative(post.createdAt)
        return VStack(alignment: .leading, spacing: 0) {
            sourceRow("x", label: time.isEmpty ? "X" : "X · " + time, status: nil)
                .staggerIn(0)
            Text(XText.author(post) ?? "X")
                .font(.system(.title, weight: .bold))
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .padding(.top, Space.l)
                .accessibilityAddTraits(.isHeader)
                .staggerIn(1)
            Text(summary ?? XText.noSummary)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.white.opacity(summary == nil ? 0.6 : 0.92))
                .lineLimit(6)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.s)
                .staggerIn(2)
            if !stats.isEmpty {
                statRow(stats)
                    .padding(.top, Space.xl)
                    .staggerIn(3)
            }
        }
    }

    /// 출처 타일 + 출처 이름 + 상태 알약("오늘 처음"은 신호점이 맥박)
    private func sourceRow(_ source: String, label: String, status: ItemStatus?) -> some View {
        HStack(spacing: 10) {
            NewsSourceTile(source: source, size: 34, onBrand: true)
            Text(label)
                .font(Typo.eyebrowStrong)
                .foregroundStyle(Color.white.opacity(0.78))
                .lineLimit(1)
            if let status {
                HStack(spacing: 6) {
                    if status == .newToday {
                        Blip(color: signal, size: 6)
                    }
                    Text(status.text)
                        .font(Typo.fine.weight(.semibold))
                        .foregroundStyle(status == .newToday ? signal : Color.white.opacity(0.78))
                }
                .padding(.horizontal, Space.s)
                .padding(.vertical, Space.xs)
                .background(Capsule().fill(Color.white.opacity(0.1)))
            }
        }
    }

    /// 지표 칸(최대 3): 굴러가는 숫자(stat) + 아래 이름(fine)
    private func statRow(_ stats: [StatCell]) -> some View {
        HStack(spacing: Space.s) {
            ForEach(stats) { cell in
                VStack(alignment: .leading, spacing: 2) {
                    RollingNumber(value: NewsRowMetric.number(cell.value), text: cell.value, font: Typo.stat,
                                  color: cell.emphasized ? Palette.onBrandAccent : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if !cell.caption.isEmpty {
                        Text(cell.caption)
                            .font(Typo.fine)
                            .foregroundStyle(Color.white.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, Space.m)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: 아래 버튼

    @ViewBuilder
    private var actions: some View {
        switch page.kind {
        case .item(let item, _, _):
            HStack(spacing: 10) {
                detailButton
                circleButton(saved ? "bookmark.fill" : "bookmark", label: saved ? "저장 취소" : "저장",
                             bounce: saved, action: onSave)
                circleButton(LinkRouting.menuSymbol(item.url), label: "원문", bounce: false, action: onOriginal)
            }
        case .post(let post):
            HStack(spacing: 10) {
                detailButton
                if let raw = Clean.text(post.url), let url = URL(string: raw) {
                    ShareLink(item: url) {
                        circleFace("square.and.arrow.up")
                    }
                    .buttonStyle(PressScale(scale: 0.92, pressedTint: false))
                    .accessibilityLabel("공유")
                }
            }
        }
    }

    private var detailButton: some View {
        Button(action: onDetail) {
            HStack(spacing: 6) {
                Text("자세히 보기")
                Image(systemName: "arrow.right")
                    .font(.system(size: 14, weight: .bold))
            }
            .font(Typo.bodyLede)
            .foregroundStyle(Palette.brandNavy)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: buttonHeight)
            .background(Capsule().fill(Color.white))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale(scale: 0.96, pressedTint: false))
        .accessibilityLabel("자세히")
    }

    private func circleButton(_ symbol: String, label: String, bounce: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            circleFace(symbol)
                .symbolEffect(.bounce, value: bounce)
        }
        .buttonStyle(PressScale(scale: 0.92, pressedTint: false))
        .accessibilityLabel(label)
    }

    private func circleFace(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: buttonHeight, height: buttonHeight)
            .background(Circle().fill(Color.white.opacity(0.14)))
            .contentShape(Circle())
    }
}
