import XCTest

/// 다국어: 언어마다 주요 화면을 돌며 ① 그 언어가 아닌 글자(영어 화면의 한글) ② 번역 키가 그대로 보임 ③ 그 언어에서만 죽음 을 잡는다.
/// 요소는 문구가 아니라 자리 · 종류 · 식별자로 찾는다. 화면마다 스크린샷을 남긴다(잘림은 사람이 · QA 가 그림으로 본다).
class QALocaleBase: QABase {
    var issues: [String] = []

    func scan(_ screen: String) {
        sleep(1)
        XCTAssertEqual(app.state, .runningForeground, "\(lang): \(screen) 에서 앱이 죽었다")
        shot("\(lang)-\(screen)")
        let els = app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex
        var seen = Set<String>()
        for e in els {
            guard e.exists else { continue }
            let l = e.label
            if l.isEmpty || seen.contains(l) { continue }
            seen.insert(l)
            if isSystemPhotoUI(e) { continue }
            if l.range(of: "^[a-z][A-Za-z0-9]*([._][A-Za-z0-9]+)+$", options: .regularExpression) != nil {
                issues.append("[\(lang)/\(screen)] 번역 키가 그대로 보임: \(l)")
            }
            if lang != "ko", l.range(of: "[가-힣]", options: .regularExpression) != nil {
                issues.append("[\(lang)/\(screen)] 한글이 보임: \(l)")
            }
        }
    }

    func isSystemPhotoUI(_ e: XCUIElement) -> Bool { e.identifier.hasPrefix("PX") }

    func tile(_ i: Int) -> XCUIElement {
        app.buttons.allElementsBoundByIndex.filter { $0.frame.width > 180 && $0.frame.width < 200 && $0.frame.height > 120 }[i]
    }

    func runTour() {
        app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", locale, "-leeo.celebration.done", "(welcome)"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        if app.collectionViews.firstMatch.waitForExistence(timeout: 3) {
            scan("onboarding-1")
            for i in 2...4 {
                let wide = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width > 300 && $0.frame.minY > 700 && $0.frame.height < 70 }
                guard app.collectionViews.firstMatch.exists, let b = wide.last else { break }
                b.tap(); sleep(1)
                if app.collectionViews.firstMatch.exists { scan("onboarding-\(i)") }
            }
        }
        dismissBanners()
        deleteAllPatterns()
        scan("home")

        settingsButton.tap(); sleep(2); scan("settings")
        app.swipeUp(); scan("settings-bottom")
        goHome()

        // Plus 카드(홈 맨 아래 넓은 카드)
        let plus = app.buttons.allElementsBoundByIndex.last { $0.frame.width > 380 && $0.frame.height > 60 && $0.frame.height < 130 && $0.frame.minY > 600 }
        XCTAssertNotNil(plus, "\(lang): 홈에 Plus 카드가 없다"); plus?.tap()
        XCTAssertTrue(waitFor(10) { self.paywallShown }, "\(lang): 페이월이 뜨지 않음")
        scan("paywall")
        app.swipeUp(); scan("paywall-2")
        app.swipeUp(); scan("paywall-3")
        app.buttons.matching(identifier: "xmark").allElementsBoundByIndex.first { $0.frame.width >= 40 }?.tap(); sleep(1)
        goHome()

        openMakerWithFirstPhoto(); scan("maker")
        app.swipeUp(); scan("maker-2")
        makeButton.tap(); XCTAssertTrue(waitFor { self.summary() != nil }, "\(lang): 도안 상세가 뜨지 않음")
        scan("detail")
        let seg = app.buttons.allElementsBoundByIndex.filter { $0.frame.height == 32 && $0.frame.width > 120 && $0.frame.width < 140 }
        if seg.count == 3 { seg[2].tap(); scan("detail-symbols") }
        app.swipeUp(); scan("detail-colors")
        colorRows.first?.tap(); sleep(2); scan("replace-color")
        app.navigationBars.allElementsBoundByIndex.last?.buttons.firstMatch.tap(); sleep(1)
        openMoreMenu(); scan("more-menu"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap(); sleep(1)
        goHome()
        scan("home-with-pattern")

        for (i, name) in ["pixelate", "trace", "draw"].enumerated() {
            tile(i).tap(); sleep(3); scan(name); goHome()
            XCTAssertTrue(settingsButton.isHittable, "\(lang): \(name) 에서 홈으로 돌아오지 못함")
        }
        deleteAllPatterns()
        XCTAssertTrue(issues.isEmpty, "\(lang) 번역 문제 \(issues.count)건:\n" + issues.joined(separator: "\n"))
    }
}

final class QALocaleKoTests: QALocaleBase {
    func testKoreanTour() { lang = "ko"; locale = "ko_KR"; runTour() }
}

final class QALocaleEnTests: QALocaleBase {
    func testEnglishTour() { lang = "en"; locale = "en_US"; runTour() }
}
