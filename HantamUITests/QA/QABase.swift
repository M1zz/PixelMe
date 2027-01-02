import XCTest

/// QA 테스트 공통: 언어 고정 실행, 온보딩 넘기기, 도안 만들기 · 지우기, 화면 기록.
class QABase: XCTestCase {
    var app: XCUIApplication!
    var lang = "ko", locale = "ko_KR"

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    func launch(extra: [String] = []) {
        app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", locale,
                               "-leeo.celebration.done", "(welcome)"] + extra
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        passOnboardingIfShown()
        dismissBanners()
    }

    func relaunch() {
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        sleep(2)
    }

    /// 온보딩(가로로 넘기는 장)이 보이면 맨 아래 넓은 버튼을 끝까지 누른다. 문구가 아니라 자리로 찾는다.
    func passOnboardingIfShown() {
        let pager = app.collectionViews.firstMatch
        guard pager.waitForExistence(timeout: 3) else { return }
        for _ in 0..<6 {
            guard pager.exists else { return }
            let wide = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width > 300 && $0.frame.minY > 700 && $0.frame.height < 70 }
            guard let b = wide.last else { break }
            b.tap(); sleep(1)
        }
    }

    /// 홈 아래쪽 업데이트 안내 띠(작은 xmark)가 있으면 닫는다.
    func dismissBanners() {
        let x = app.buttons.matching(identifier: "xmark").allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width < 20 }
        x.first?.tap()
    }

    var settingsButton: XCUIElement { app.buttons["gearshape.fill"] }

    // MARK: 도안

    /// 홈의 '내 도안' 카드: "이름, 재료 · 가로×세로"
    var patternCards: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^.+, (Perler|Hama Midi|Artkal S|DMC) · [0-9]+×[0-9]+$"))
    }

    /// 상세의 색 목록 한 줄: "기호, 색번호, 이름, 개수"
    var colorRows: [XCUIElement] {
        app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^[^,]+, [^,]+, .+, [0-9,]+$"))
            .allElementsBoundByIndex.filter { $0.frame.width > 300 }
    }

    func rowParts(_ e: XCUIElement) -> (code: String, count: Int) {
        let p = e.label.components(separatedBy: ", ")
        return (p[1], Int(p.last!.replacingOccurrences(of: ",", with: ""))!)
    }

    /// 상세 요약 "비즈 638개 · 12색" → (638, 12)
    func summary() -> (total: Int, colors: Int)? {
        let t = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[^·]*[0-9][^·]*( · | in )[0-9]+[^·0-9]*$")).allElementsBoundByIndex
            .first { !$0.label.contains("cm") && !$0.label.contains("(") }
        guard let l = t?.label else { return nil }
        let nums = l.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }.compactMap(Int.init)
        let joined = l.replacingOccurrences(of: ",", with: "")
        let n2 = joined.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }.compactMap(Int.init)
        _ = nums
        return n2.count >= 2 ? (n2[0], n2[1]) : nil
    }

    /// 시뮬레이터에 처음부터 든 풍경 사진 여섯 장 가운데 고를 순서(최근 것부터 0~5).
    var photoIndex = 3

    /// 사진 고르기 화면에서 풍경 사진을 찾는다. 다른 앱의 시험이 글자 그림을 얼마든지 넣을 수 있어
    /// 자리가 아니라 찍은 해(2009 · 2011 · 2012 · 2018)로 찾고, 보일 때까지 내린다.
    func samplePhoto(_ i: Int) -> XCUIElement {
        let grid = app.descendants(matching: .any).matching(identifier: "PXGGridLayout-Info")
        XCTAssertTrue(grid.firstMatch.waitForExistence(timeout: 15), "사진 앨범이 열리지 않음")
        sleep(1)
        let photo = grid.matching(NSPredicate(format: "label MATCHES %@", ".*(2009|2011|2012|2018).*")).element(boundBy: i)
        for _ in 0..<12 where !(photo.exists && photo.isHittable && photo.frame.midY < 800) { app.swipeUp(); sleep(1) }
        XCTAssertTrue(photo.exists, "풍경 사진을 찾지 못함")
        return photo
    }

    /// 사진으로 도안 → 앨범에서 사진 고르기 → 도안 만들기 화면
    func openMakerWithFirstPhoto() {
        let card = app.buttons.element(boundBy: 1) // 설정 다음 큰 카드
        let photoCard = app.buttons.allElementsBoundByIndex.first { $0.frame.minY > 100 && $0.frame.minY < 160 && $0.frame.width > 300 } ?? card
        photoCard.tap()
        samplePhoto(photoIndex).tap()
        XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: 20), "도안 만들기 화면이 뜨지 않음")
        sleep(2)
    }

    /// 도안 만들기 화면의 맨 아래 큰 버튼(도안 만들기)
    var makeButton: XCUIElement {
        app.buttons.allElementsBoundByIndex.last { $0.isHittable && $0.frame.width > 380 && $0.frame.minY > 780 } ?? app.buttons["도안 만들기"]
    }

    @discardableResult
    func createPattern(material: String? = nil) -> (total: Int, colors: Int) {
        openMakerWithFirstPhoto()
        if let m = material { app.buttons[m].tap(); sleep(2) }
        makeButton.tap()
        XCTAssertTrue(waitFor { self.summary() != nil }, "도안 상세가 뜨지 않음")
        sleep(1)
        return summary()!
    }

    /// 열린 시트 · 화면을 닫아 홈으로
    func goHome() {
        for _ in 0..<6 {
            if settingsButton.isHittable { return }
            let nb = app.navigationBars.allElementsBoundByIndex.last { $0.isHittable }
            if let b = nb?.buttons.allElementsBoundByIndex.first(where: { $0.isHittable && $0.frame.minX < 100 }) { b.tap() }
            else { app.swipeDown(velocity: .fast) }
            sleep(1)
        }
    }

    func openMoreMenu() {
        app.navigationBars.buttons.allElementsBoundByIndex.last { $0.isHittable && $0.frame.minX > 340 }!.tap()
        sleep(1)
    }

    /// 상세가 열린 상태에서 그 도안을 지운다
    func deleteOpenPattern() {
        openMoreMenu()
        app.buttons.matching(identifier: "trash").firstMatch.tap(); sleep(1)
        // 확인을 묻는다면 파괴적 버튼을 누른다
        if app.alerts.count > 0 { app.alerts.buttons.allElementsBoundByIndex.last!.tap() }
        else {
            let confirm = app.sheets.buttons.allElementsBoundByIndex.first ?? app.buttons.allElementsBoundByIndex.first { $0.isHittable && $0.identifier == "trash" }
            confirm?.tap()
        }
        sleep(2)
    }

    /// 격리: 남아 있는 도안을 모두 지운다
    func deleteAllPatterns() {
        goHome()
        var guardN = 0
        while patternCards.count > 0 && guardN < 12 {
            guardN += 1
            patternCards.firstMatch.tap(); sleep(2)
            deleteOpenPattern()
            goHome()
        }
        XCTAssertEqual(patternCards.count, 0, "도안을 다 지우지 못함")
    }

    var paywallShown: Bool {
        // 페이월: 요금 칸(Selected 인 큰 버튼 둘 이상) + 닫기 xmark
        app.buttons.matching(identifier: "xmark").allElementsBoundByIndex.contains { $0.frame.width >= 40 && $0.frame.minX < 60 }
    }

    // MARK: 기타

    func waitFor(_ timeout: TimeInterval = 20, _ cond: @escaping () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if cond() { return true }; usleep(500_000) }
        return cond()
    }

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func dumpTree(_ name: String) {
        let a = XCTAttachment(string: app.debugDescription); a.name = name + ".txt"; a.lifetime = .keepAlways; add(a)
    }

    override func tearDown() {
        if let run = testRun, run.failureCount > 0, app != nil, app.state == .runningForeground {
            shot("FAIL-\(name)"); dumpTree("FAIL-\(name)")
        }
        super.tearDown()
    }
}
