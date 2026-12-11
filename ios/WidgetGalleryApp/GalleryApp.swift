import SwiftUI
import WidgetKit

// 홍보 영상·App Store 이미지용 위젯 실제 화면 찍기 앱('.github/workflows/ios-screenshots.yml'만 만든다, 배포하지 않음).
// 위젯 코드(Widget/*.swift)를 워크플로가 GalleryWidget/ 으로 복사하면서 @main 묶음(TrendWidget.swift)을 빼고,
// 읽기 전용인 \.widgetFamily 를 이 앱의 \.galleryFamily 로 바꾼다(앱 안에서는 위젯 크기를 정할 수 없어서). 나머지는 위젯 코드 그대로,
// 데이터는 위젯과 같은 FeedStore.load(그날 공개 피드)다. 바탕은 위젯의 containerBackground 대신 같은 WidgetSurface를 깐다.

private struct GalleryFamilyKey: EnvironmentKey {
    static let defaultValue: WidgetFamily = .systemSmall
}

extension EnvironmentValues {
    var galleryFamily: WidgetFamily {
        get { self[GalleryFamilyKey.self] }
        set { self[GalleryFamilyKey.self] = newValue }
    }
}

@main
struct GalleryApp: App {
    var body: some Scene {
        WindowGroup { GalleryView() }
    }
}

private struct GalleryView: View {
    @State private var snap: Snapshot?
    private let page = ProcessInfo.processInfo.arguments.contains("-page2") ? 2 : 1

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(rgb: 0x3B56D6), Color(rgb: 0x1A2766), Color(rgb: 0x0D1430)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            if let snap {
                content(snap)
            }
        }
        .task { snap = await FeedStore.load() }
    }

    @ViewBuilder
    private func content(_ snap: Snapshot) -> some View {
        let now = Date()
        let feed = FeedEntry(date: now, snapshot: snap, rotation: 0, isPlaceholder: false)
        let brief = BriefingEntry(date: now, snapshot: snap, isPlaceholder: false)
        VStack(spacing: 24) {
            if page == 1 {
                tile(HotWidgetView(entry: feed), .systemMedium, "w-hot-medium")
                tile(BriefingWidgetView(entry: brief), .systemMedium, "w-brief-medium")
                HStack(spacing: 24) {
                    tile(HotWidgetView(entry: feed), .systemSmall, "w-hot-small")
                    tile(BriefingWidgetView(entry: brief), .systemSmall, "w-brief-small")
                }
            } else {
                tile(HotWidgetView(entry: feed), .systemLarge, "w-hot-large")
                tile(FreshWidgetView(entry: feed), .systemMedium, "w-fresh-medium")
            }
        }
        .padding(.top, 20)
    }

    /// 위젯 한 칸(아이폰 6.9″ 홈 화면 크기: small 170, medium 364×170, large 364×382)
    private func tile<V: View>(_ view: V, _ family: WidgetFamily, _ id: String) -> some View {
        let size: CGSize = switch family {
        case .systemSmall: CGSize(width: 170, height: 170)
        case .systemLarge: CGSize(width: 364, height: 382)
        default: CGSize(width: 364, height: 170)
        }
        // 앱 안에서는 위젯 줄의 Link가 버튼처럼 그려져 글자가 강조색·가운데 정렬로 바뀐다. 위젯에서처럼 보이게 되돌린다.
        return view
            .buttonStyle(.plain)
            .tint(.primary)
            .multilineTextAlignment(.leading)
            .widgetChrome()
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(WidgetSurface(family: family))
            .environment(\.galleryFamily, family)
            .environment(\.colorScheme, .dark)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(id)
    }
}
