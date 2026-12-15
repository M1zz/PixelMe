import XCTest

/// 앱을 강제로 끄고 다시 켜도 만든 것 · 고친 것 · 지운 것이 그대로인가.
final class QAPersistenceTests: QABase {

    override func setUp() { super.setUp(); launch(); deleteAllPatterns() }

    func testCreatedPatternSurvivesRelaunch() {
        createPattern()
        let rows = colorRows.map(\.label)
        goHome()
        let card = patternCards.firstMatch.label
        relaunch()
        XCTAssertTrue(patternCards.firstMatch.waitForExistence(timeout: 10), "다시 켠 홈에 도안이 없다")
        XCTAssertEqual(patternCards.firstMatch.label, card)
        patternCards.firstMatch.tap()
        XCTAssertTrue(waitFor { self.summary() != nil })
        XCTAssertEqual(colorRows.map(\.label), rows, "다시 켠 뒤 색 목록이 다르다")
    }

    func testRenameSurvivesRelaunch() { renameCheck("QA강아지") }
    /// 한글 조합 탓인지 가르려고 영문 이름으로도 본다
    func testRenameLatinSurvivesRelaunch() { renameCheck("QAdog") }

    /// 자판의 return 으로 입력을 끝낸 뒤 저장 — 그래도 안 닫히면 앱 문제
    func testRenameAfterReturnKey() {
        createPattern()
        openMoreMenu()
        app.buttons.matching(identifier: "pencil").firstMatch.tap(); sleep(1)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.clearAndType("QAcat")
        field.typeText("\n"); sleep(1)
        if app.alerts.count > 0 { app.alerts.buttons["저장"].tap(); sleep(2) }
        if app.alerts.count > 0 { app.alerts.buttons["저장"].tap(); sleep(2) }  // 한 번 더
        shot("after-return-save")
        XCTAssertEqual(app.alerts.count, 0, "return · 저장을 두 번 눌러도 이름 창이 닫히지 않았다")
        goHome()
        XCTAssertTrue(patternCards.firstMatch.label.hasPrefix("QAcat,"), "이름이 바뀌지 않음: \(patternCards.firstMatch.label)")
    }

    func renameCheck(_ newName: String) {
        createPattern()
        openMoreMenu()
        app.buttons.matching(identifier: "pencil").firstMatch.tap(); sleep(1)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "이름 입력 칸이 없다")
        field.clearAndType(newName)
        app.alerts.buttons["저장"].tap(); sleep(2)
        shot("after-save-\(newName)")
        XCTAssertEqual(app.alerts.count, 0, "저장을 눌렀는데 이름 창이 닫히지 않았다")
        goHome()
        XCTAssertTrue(patternCards.firstMatch.label.hasPrefix(newName + ","), "이름이 바뀌지 않음: \(patternCards.firstMatch.label)")
        relaunch()
        XCTAssertTrue(patternCards.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(patternCards.firstMatch.label.hasPrefix(newName + ","), "다시 켠 뒤 이름이 되돌아갔다: \(patternCards.firstMatch.label)")
    }

    func testReplacedColorSurvivesRelaunch() {
        createPattern()
        colorRows[0].tap(); sleep(2)
        let cand = app.buttons.allElementsBoundByIndex.first { $0.isHittable && $0.frame.minX == 20 && $0.frame.width > 380 && $0.label.contains(", ") && !$0.isSelected }!
        cand.tap(); sleep(3)
        let rows = colorRows.map(\.label)
        relaunch()
        patternCards.firstMatch.tap()
        XCTAssertTrue(waitFor { self.summary() != nil })
        XCTAssertEqual(colorRows.map(\.label), rows, "바꾼 색이 다시 켠 뒤 남지 않았다")
    }

    func testDeletedPatternStaysDeleted() {
        createPattern(); goHome()
        createPattern()
        deleteOpenPattern(); goHome()
        XCTAssertEqual(patternCards.count, 1, "지운 도안이 홈에 남아 있다")
        relaunch()
        sleep(2)
        XCTAssertEqual(patternCards.count, 1, "다시 켠 뒤 지운 도안이 되살아났다")
    }
}

extension XCUIElement {
    func clearAndType(_ text: String) {
        if let v = value as? String, !v.isEmpty, v != placeholderValue {
            let del = String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count + 2)
            typeText(del)
        }
        typeText(text)
    }
}
