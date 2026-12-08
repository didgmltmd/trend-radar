import XCTest

// App Store 미리보기용 실제 화면 찍기. '.github/workflows/ios-screenshots.yml'이 시뮬레이터에서 돌린다(앱 동작 시험이 아니다).
// 찍을 항목은 워크플로가 그날 피드에서 골라 환경 변수로 넘긴다(xcodebuild의 TEST_RUNNER_ 접두어가 빠진 이름):
//   SHOT_ITEM_ID      기술 카드로 열 피드 항목 id(지금 뜨는 첫 항목)
//   SHOT_TOPIC        추세 탭에서 열 주제 이름
//   SHOT_ORIENTATION  아이패드 방향(landscape / portrait)
// 이 빌드에는 X 열쇠가 없어 소식 탭에 X 구간이 없다(나눔용 앱과 같은 화면).
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private var env: [String: String] { ProcessInfo.processInfo.environment }

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = env["SHOT_ORIENTATION"] == "portrait" ? .portrait : .landscapeLeft
        } else {
            XCUIDevice.shared.orientation = .portrait
        }
        app.launch()
    }

    /// 정지 화면: 브리핑 → 브리핑 아래 → 소식 → 기술 카드 → 기술 카드 아래 → 추세 → 주제 상세
    func testCapture() {
        pause(7)                                   // 첫 받기(소식·브리핑·설명)
        tab("브리핑"); pause(2.5); snap("01-briefing")
        note("01-briefing-tree")                   // 큰 제목이 그려지는지 확인용(접근성 트리)
        scroll(0.35); pause(2); snap("02-briefing-more")
        tab("소식"); pause(2.5); snap("03-news")
        openItem(); pause(3); snap("04-detail")
        scroll(0.4); pause(2); snap("05-detail-more")
        back(); pause(1.5)
        tab("추세"); pause(3); snap("06-trends")
        if openTopic() { pause(3); snap("07-topic") }
    }

    /// 둘러보기 영상(워크플로가 화면을 녹화하는 동안 돈다): 사람이 쓰는 속도로 천천히
    func testWalkthrough() {
        pause(7)
        tab("브리핑"); pause(3)
        scroll(0.3); pause(2.2)
        scroll(-0.3); pause(1.2)
        tab("소식"); pause(2.6)
        openItem(); pause(3)
        scroll(0.35); pause(2.2)
        back(); pause(1.2)
        tab("추세"); pause(2.8)
        if openTopic() { pause(3.2) }
        pause(1)
    }

    /// 위젯 찍기 앱(WidgetGallery, 위젯 코드 그대로)을 띄워 위젯들을 찍는다. SHOT_PAGE=2면 큰 위젯 쪽.
    /// 위젯마다 자리(접근성 식별자 w-…의 frame)를 트리 글로 남겨 잘라 쓸 수 있게 한다.
    func testWidgets() {
        app.terminate()
        let gallery = XCUIApplication(bundleIdentifier: "com.didgmltmd.trendradar.gallery")
        gallery.launchArguments = env["SHOT_PAGE"] == "2" ? ["-page2"] : []
        gallery.launch()
        pause(9)
        let page = env["SHOT_PAGE"] ?? "1"
        snap("widgets-\(page)")
        let tree = XCTAttachment(string: gallery.debugDescription)
        tree.name = "widgets-\(page)-tree"
        tree.lifetime = .keepAlways
        add(tree)
    }

    // MARK: 도구

    private func pause(_ seconds: Double) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// 화면을 손가락으로 천천히 끌어 넘긴다(양수: 위로 = 아래 내용 보기). 화면 높이에 대한 비율.
    private func scroll(_ amount: Double) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: amount > 0 ? 0.72 : 0.3))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: amount > 0 ? 0.72 - amount : 0.3 - amount))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 600, thenHoldForDuration: 0.3)
    }

    /// 밀어 넣은 화면에서 뒤로(기술 카드는 탭 막대를 숨기므로 탭을 바꾸기 전에 돌아간다)
    private func back() {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        if button.waitForExistence(timeout: 2) { button.tap() }
    }

    /// 접근성 트리를 글로 남긴다(화면에 무엇이 그려졌는지 확인용)
    private func note(_ name: String) {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name
        tree.lifetime = .keepAlways
        add(tree)
    }

    private func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// 탭 막대 버튼(아이폰 아래 막대·아이패드 위 떠 있는 막대 모두). 이름 뒤에 배지('새')가 붙어도 찾는다.
    private func tab(_ name: String) {
        let inBar = app.tabBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        if inBar.waitForExistence(timeout: 3) { inBar.tap(); return }
        let any = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).firstMatch
        if any.waitForExistence(timeout: 3) { any.tap() }
    }

    /// 지금 탭(소식)에 기술 카드를 연다(딥링크: 탭을 바꾸지 않고 지금 탭에 쌓는다)
    private func openItem() {
        guard let id = env["SHOT_ITEM_ID"],
              let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "trendradar://item?id=\(encoded)&list=hot") else { return }
        app.open(url)
    }

    /// 추세 탭에서 주제 하나를 연다(이름을 담은 버튼)
    private func openTopic() -> Bool {
        guard let topic = env["SHOT_TOPIC"] else { return false }
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", topic)).firstMatch
        guard card.waitForExistence(timeout: 4), card.isHittable else { return false }
        card.tap()
        return true
    }
}
