import SwiftUI

// 줌 전환 부품(개편 v3 명세 I5). 목록 줄에서 기술 카드가 커지며 열린다.
// iOS 18 이상: 출발 줄 = matchedTransitionSource(id:in:), 도착 화면 = navigationTransition(.zoom(sourceID:in:)).
// iOS 17·움직임 줄이기: 아무것도 하지 않는다(기본 밀어 넣기).
//
// 사용법
//   1) 네임스페이스 뿌리: 탭마다 NavigationStack을 감싸는 곳(또는 그 바깥)에 한 번.
//        TabShell(...) { ... }.zoomNamespaceRoot()
//      합칠 때 토대에 붙일 한 줄(Layout.swift TabShell.body의 Group 끝):
//        .zoomNamespaceRoot()
//      그러면 모든 탭의 목록과 밀어 넣은 화면이 같은 네임스페이스를 받는다(화면 파일에서는 따로 붙이지 않음).
//      뿌리가 없으면 zoomSource·zoomDestination은 아무것도 하지 않는다(안전).
//   2) 출발 줄: 누르면 그 경로를 여는 줄·카드에
//        FeedRowButton(...).zoomSource(id: route.zoomID)
//   3) 도착 화면: 경로를 그리는 화면 뿌리에(기술 카드는 DetailView가 이미 붙임)
//        DetailView(...).zoomDestination(id: route.zoomID)
//
// 출발 줄이 화면에 없는데(소식 줄에 zoomSource가 아직 없음, 딥링크로 열림) 도착 쪽에 zoom을 걸면 iOS가 화면 가운데에서
// 커지는 엉뚱한 전환을 하므로, 출발 줄이 지금 보이는 id만 줌으로 연다(ZoomRegistry). 나머지는 기본 밀어 넣기.

// MARK: - 환경

/// 줌 전환 한 벌: 네임스페이스 + 지금 화면에 보이는 출발 줄 id들
struct ZoomContext {
    let namespace: Namespace.ID
    let registry: ZoomRegistry
}

/// 지금 화면에 나타나 있는 출발 줄 id. 그리기와 무관한 기록이라 지켜보지 않는다(값이 바뀌어도 화면을 다시 그리지 않음).
final class ZoomRegistry {
    private var counts: [String: Int] = [:]

    func appeared(_ id: String) {
        counts[id, default: 0] += 1
    }

    func disappeared(_ id: String) {
        guard let n = counts[id] else { return }
        counts[id] = n > 1 ? n - 1 : nil
    }

    func contains(_ id: String) -> Bool {
        (counts[id] ?? 0) > 0
    }
}

struct ZoomContextKey: EnvironmentKey {
    static var defaultValue: ZoomContext? { nil }
}

extension EnvironmentValues {
    /// 줌 전환 네임스페이스(zoomNamespaceRoot가 넣는다). 없으면 nil.
    var zoomContext: ZoomContext? {
        get { self[ZoomContextKey.self] }
        set { self[ZoomContextKey.self] = newValue }
    }
}

// MARK: - 경로 id

extension Route {
    /// 출발 줄과 도착 화면이 맞춰 쓸 id. 같은 경로면 같은 값(넘기기 범위는 빼고 항목만 본다).
    var zoomID: String {
        switch self {
        case .item(let ref): return "item|" + (ref.id ?? ref.url ?? "")
        case .briefingItem(let ref): return "briefing|\(ref.section.rawValue)|\(ref.index)"
        case .saved(let ref): return "saved|" + ref.id
        case .topic(let id): return "topic|" + id
        case .referenceList: return "reference"
        case .xPost(let ref): return "x|" + ref.id
        }
    }
}

// MARK: - 붙이는 법

extension View {
    /// 네임스페이스 뿌리. 탭마다 NavigationStack을 감싸는 곳에 한 번 붙인다.
    func zoomNamespaceRoot() -> some View {
        modifier(ZoomNamespaceRoot())
    }

    /// 출발 줄(iOS 18+). 누르면 id의 화면을 여는 줄·카드에 붙인다.
    func zoomSource(id: String) -> some View {
        modifier(ZoomSource(id: id))
    }

    /// 도착 화면(iOS 18+). 밀어 넣는 화면 뿌리에 붙인다. 출발 줄이 지금 보이지 않으면 기본 밀어 넣기.
    func zoomDestination(id: String) -> some View {
        modifier(ZoomDestination(id: id))
    }
}

private struct ZoomNamespaceRoot: ViewModifier {
    @Namespace private var namespace
    @State private var registry = ZoomRegistry()

    func body(content: Content) -> some View {
        content.environment(\.zoomContext, ZoomContext(namespace: namespace, registry: registry))
    }
}

private struct ZoomSource: ViewModifier {
    let id: String
    @Environment(\.zoomContext) private var zoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            if let zoom, !reduceMotion {
                content
                    .matchedTransitionSource(id: id, in: zoom.namespace)
                    .onAppear { zoom.registry.appeared(id) }
                    .onDisappear { zoom.registry.disappeared(id) }
            } else {
                content
            }
        } else {
            content
        }
    }
}

private struct ZoomDestination: ViewModifier {
    let id: String
    @Environment(\.zoomContext) private var zoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 처음 그려질 때 출발 줄이 보였는지(밀어 넣는 순간 한 번 정한다. 돌아갈 때 같은 전환을 쓰도록 바꾸지 않는다)
    @State private var zooms: Bool?

    @ViewBuilder
    func body(content: Content) -> some View {
        let usable = zoom != nil && !reduceMotion && (zooms ?? (zoom?.registry.contains(id) ?? false))
        if #available(iOS 18.0, *) {
            if usable, let zoom {
                content
                    .navigationTransition(.zoom(sourceID: id, in: zoom.namespace))
                    .onAppear { if zooms == nil { zooms = true } }
            } else {
                content
                    .onAppear { if zooms == nil { zooms = false } }
            }
        } else {
            content
        }
    }
}
