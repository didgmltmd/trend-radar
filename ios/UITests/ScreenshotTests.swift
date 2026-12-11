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

    /// 정지 화면: 브리핑 → (접힌 머리) → 브리핑 아래 → 소식 → (접힌 머리 + 고정 구간·칩) → 브리핑으로 갔다 옴(스크롤 위치 유지)
    /// → 기술 카드 → 기술 카드 아래 → 추세 → 주제 상세 → 저장함 → 브리핑 스크롤 → 브리핑 다시 누름(맨 위로 + 머리 펼침)
    func testCapture() {
        pause(7)                                   // 첫 받기(소식·브리핑·설명)
        tab("브리핑"); pause(2.5); snap("01-briefing")
        note("01-briefing-tree")                   // 머리·탭바가 그려지는지 확인용(접근성 트리)
        scroll(0.12, x: listX); pause(1.5); snap("01b-briefing-collapsed")
        scroll(0.3, x: listX); pause(2); snap("02-briefing-more")
        tab("소식"); pause(2.5); snap("03-news")
        scroll(0.25, x: listX); pause(1.5); snap("03b-news-collapsed")
        // 탭을 오가도 스크롤 위치가 남는지(탭 4개를 살려 둠). 딥링크 전에 본다.
        tab("브리핑"); pause(1.5); snap("03c-briefing-kept")
        tab("소식"); pause(1.5)
        openItem(); pause(3); snap("04-detail")
        scroll(0.4, x: detailX); pause(2); snap("05-detail-more")
        back(); pause(1.5)
        tab("추세"); pause(3); snap("06-trends")
        if openTopic() {
            pause(3); snap("07-topic")
            back(); pause(1.5)                     // 밀어 넣은 화면에서는 탭바가 숨으므로 먼저 돌아간다
        }
        tab("저장함"); pause(2); snap("08-saved")
        tab("브리핑"); pause(1.5)
        scroll(0.3, x: listX); pause(1.5); snap("09-briefing-scrolled")
        tab("브리핑"); pause(1.5); snap("10-briefing-top")   // 같은 탭 다시 누름
        note("10-briefing-tree")
        // 브리핑·추세(작업자 A): 머리 카드 첫 줄 펼침 → 추세 그래프 칩 바꾸기(그래프 전환) → 추세 아래
        let firstLine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1번")).firstMatch
        if firstLine.waitForExistence(timeout: 2), firstLine.isHittable {
            firstLine.tap(); pause(1.5); snap("a1-briefing-expanded")
            firstLine.tap(); pause(1)
        }
        tab("추세"); pause(2)
        // 칩 줄은 VoiceOver에서 조절 요소 하나("그래프로 볼 주제")라, 그 자리의 가운데(둘째 칩 쪽)를 누른다
        let chips = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "그래프로 볼 주제")).firstMatch
        if chips.waitForExistence(timeout: 2) {
            chips.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            pause(1.5); snap("a2-trends-chip")
        }
        scroll(0.35, x: listX); pause(1.5); snap("a3-trends-more")
        // 작업자 B: 넘겨 보기(몰입 모드, I7) — 소식 머리의 '넘겨 보기' → 첫 장 → 위로 한 번 넘김 → 닫기
        tab("소식"); pause(1.5)
        let reel = app.buttons.matching(NSPredicate(format: "label == %@", "넘겨 보기")).firstMatch
        if reel.waitForExistence(timeout: 3), reel.isHittable {
            reel.tap(); pause(2.5); snap("b1-reel")
            app.swipeUp(); pause(2); snap("b2-reel-next")
            let close = app.buttons.matching(NSPredicate(format: "label == %@", "닫기")).firstMatch
            if close.waitForExistence(timeout: 2) { close.tap() }
            pause(1.5); snap("b3-news-after-reel")
        }
        // 작업자 B: 목록 줄 꾹 누르기 미리보기(I3) → 닫기, 오른쪽으로 밀어 저장(I4: 북마크가 탭바 저장함으로 날아가는 중)
        let row = app.coordinate(withNormalizedOffset: CGVector(dx: listX + 0.1, dy: 0.5))
        row.press(forDuration: 1.3); pause(1.2); snap("b4-row-preview")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap(); pause(1.2)
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: listX * 0.5 + 0.1, dy: 0.5))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: listX * 0.5 + 0.1 + (listX < 0.5 ? 0.22 : 0.55), dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 900, thenHoldForDuration: 0.25)
        pause(0.3); snap("b5-swipe-save")
        pause(1.5); snap("b6-after-save")

        // 작업자 C(개편 v3): 기술 카드 접힌 머리 → 저장(떠 있는 띠) → 저장함 줄 → 저장함에서 카드 열기(iOS 18 줌) → 다 봤어요 체크
        tab("소식"); pause(1.5)
        openItem(); pause(3)
        scroll(0.1, x: detailX); pause(1.5); snap("c1-detail-collapsed")
        // 가려진 탭의 기술 카드도 트리에 남아 있어(아이패드) 누를 수 있는 첫 "저장"을 누른다
        let cSaves = app.buttons.matching(NSPredicate(format: "label == %@", "저장"))
        if cSaves.firstMatch.waitForExistence(timeout: 2) {
            for i in 0..<min(cSaves.count, 8) where cSaves.element(boundBy: i).isHittable {
                cSaves.element(boundBy: i).tap()
                break
            }
        }
        pause(1.5); snap("c2-detail-saved")
        if UIDevice.current.userInterfaceIdiom != .pad { back(); pause(1.5) }   // 아이패드는 오른쪽 칸 뿌리라 돌아갈 곳이 없다
        tab("저장함"); pause(2.5); snap("c3-saved-list")
        note("c3-saved-tree")
        let cRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "일 저장")).firstMatch
        if cRow.waitForExistence(timeout: 2), cRow.isHittable {
            cRow.tap(); pause(0.25); snap("c4-saved-zoom-mid")
            pause(2); snap("c5-saved-detail")
            back(); pause(1.5)
        }
        let cCheck = app.buttons.matching(NSPredicate(format: "label == %@", "다 봤어요")).firstMatch
        if cCheck.waitForExistence(timeout: 2), cCheck.isHittable {
            cCheck.tap(); pause(0.35); snap("c6-saved-check")
            pause(1.5); snap("c7-saved-done")
            let cDone = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "다 본 것")).firstMatch
            if cDone.waitForExistence(timeout: 2), cDone.isHittable { cDone.tap(); pause(1.2); snap("c8-saved-done-open") }
        }
    }

    /// 목록을 끄는 가로 자리: 아이패드는 왼쪽 목록 칸, 아이폰은 가운데
    private var listX: Double { UIDevice.current.userInterfaceIdiom == .pad ? 0.15 : 0.5 }
    /// 기술 카드를 끄는 가로 자리: 아이패드는 오른쪽 상세 칸
    private var detailX: Double { UIDevice.current.userInterfaceIdiom == .pad ? 0.7 : 0.5 }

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

    /// 화면을 손가락으로 천천히 끌어 넘긴다(양수: 위로 = 아래 내용 보기). 화면 높이에 대한 비율. x는 끄는 가로 자리(비율).
    private func scroll(_ amount: Double, x: Double = 0.5) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: amount > 0 ? 0.72 : 0.3))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: amount > 0 ? 0.72 - amount : 0.3 - amount))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 600, thenHoldForDuration: 0.3)
    }

    /// 밀어 넣은 화면에서 뒤로(밀어 넣은 화면은 탭바를 숨기므로 탭을 바꾸기 전에 돌아간다).
    /// 직접 만든 뒤로 버튼(accessibilityLabel "뒤로")이 있으면 그것을, 없으면 시스템 내비게이션 막대의 뒤로 버튼을 누른다.
    private func back() {
        let custom = app.buttons.matching(NSPredicate(format: "label == %@", "뒤로")).firstMatch
        if custom.waitForExistence(timeout: 1.5), custom.isHittable { custom.tap(); return }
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

    /// 탭 버튼. 떠 있는 알약 탭바(개편 v3)는 버튼 이름 = 탭 이름이다(새 브리핑 표시는 이름이 아니라 값으로 읽힘).
    /// 예전 시스템 탭 막대(이름 뒤 배지 '새')도 받아 둔다.
    private func tab(_ name: String) {
        let pill = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        if pill.waitForExistence(timeout: 3), pill.isHittable { pill.tap(); return }
        let inBar = app.tabBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        if inBar.waitForExistence(timeout: 1) { inBar.tap(); return }
        let any = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
        if any.waitForExistence(timeout: 1) { any.tap() }
    }

    /// 지금 탭(소식)에 기술 카드를 연다(딥링크: 탭을 바꾸지 않고 지금 탭에 쌓는다)
    private func openItem() {
        guard let id = env["SHOT_ITEM_ID"],
              let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "trendradar://item?id=\(encoded)&list=hot") else { return }
        app.open(url)
    }

    /// 추세 탭에서 주제 하나를 연다(이름을 담은 버튼 가운데 지금 누를 수 있는 첫 버튼)
    private func openTopic() -> Bool {
        guard let topic = env["SHOT_TOPIC"] else { return false }
        let cards = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", topic))
        guard cards.firstMatch.waitForExistence(timeout: 4) else { return false }
        for i in 0..<min(cards.count, 12) {
            let card = cards.element(boundBy: i)
            if card.isHittable {
                card.tap()
                return true
            }
        }
        return false
    }
}
