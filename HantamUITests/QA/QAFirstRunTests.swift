import XCTest

/// 새로 깐 앱: 첫 안내부터 시작해 주요 화면의 계층과 그림을 남긴다(화면이 바뀌었는지 사람이 · QA 가 본다).
/// 앱을 지우고 새로 깐 뒤 맨 먼저 돌려야 첫 안내가 나온다.
final class QAFirstRunTests: QABase {

    func record(_ n: String) { shot(n); dumpTree(n) }

    /// 첫 안내를 끝까지 넘기면 홈이 나오고, 다시 켜면 안내가 또 나오지 않는다.
    func testFirstRunGuideLeadsHome() {
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch(); sleep(4)
        record("first-0")
        var pages = 0
        while !settingsButton.isHittable && pages < 10 {
            let wide = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width > 250 && $0.frame.minY > 600 }
            guard let b = wide.last else { break }
            b.tap(); pages += 1; sleep(2); record("first-\(pages)")
        }
        XCTAssertTrue(settingsButton.isHittable, "첫 안내를 끝까지 눌렀는데 홈이 나오지 않는다")
        XCTAssertGreaterThan(pages, 0, "새로 깐 앱인데 첫 안내가 나오지 않았다")
        relaunch()
        record("first-relaunch")
        XCTAssertTrue(settingsButton.isHittable, "다시 켰더니 홈이 바로 나오지 않는다")
    }

    func testRecordMainScreens() {
        continueAfterFailure = true
        launch(); record("home")
        settingsButton.tap(); sleep(2); record("settings")
        app.swipeUp(); sleep(1); record("settings-2")
        goHome()
        openMakerWithFirstPhoto(); record("maker")
        app.swipeUp(); sleep(1); record("maker-2")
        makeButton.tap(); sleep(5); record("detail")
        app.swipeUp(); sleep(1); record("detail-2")
        app.swipeUp(); sleep(1); record("detail-3")
        app.swipeDown(); app.swipeDown(); sleep(1)
        openMoreMenu(); record("more")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap(); sleep(1)
        goHome(); record("home-with-pattern")
        for i in 0..<3 {
            let t = app.buttons.allElementsBoundByIndex.filter { $0.frame.width > 180 && $0.frame.width < 200 && $0.frame.height > 120 }
            guard i < t.count else { continue }
            t[i].tap(); sleep(3); record("tool-\(i)"); goHome()
        }
    }
}
