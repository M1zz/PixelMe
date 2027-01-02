import XCTest

/// 스토어 약속: 사진 → 실제 색표의 도안, 색마다 개수, 크기 · 색 수 조절, 세 가지 보기, 색 바꾸기, 무료 한도.
final class QAPatternTests: QABase {

    override func setUp() { super.setUp(); launch(); deleteAllPatterns() }

    /// 사진 한 장으로 도안을 만들면 색 목록의 개수 합이 전체 비즈 수와 같고, 색 수가 요약과 같다.
    func testPhotoToPattern_countsAddUp() {
        let s = createPattern()
        let rows = colorRows
        XCTAssertGreaterThan(s.total, 0)
        XCTAssertEqual(rows.count, s.colors, "요약의 색 수와 색 목록 줄 수가 다르다")
        XCTAssertEqual(rows.map { rowParts($0).count }.reduce(0, +), s.total, "색별 개수 합이 전체 비즈 수와 다르다")
        XCTAssertLessThanOrEqual(s.colors, 12, "기본 최대 12색을 넘었다")
        XCTAssertTrue(rows.allSatisfy { rowParts($0).code.hasPrefix("80-") }, "Perler 색번호가 아니다")
        goHome()
        XCTAssertEqual(patternCards.count, 1, "만든 도안이 홈 '내 도안' 에 없다")
    }

    /// 재료마다 그 회사 색표 번호로 도안이 나온다. 무료는 보드 1장(29칸) · 십자수 40칸까지.
    func testEachMaterialUsesItsChart() {
        var codesByMaterial: [String: Set<String>] = [:]
        for m in ["Hama Midi", "Artkal S", "DMC"] {
            let s = createPattern(material: m)
            let rows = colorRows
            XCTAssertEqual(rows.map { rowParts($0).count }.reduce(0, +), s.total, "\(m): 개수 합이 맞지 않다")
            codesByMaterial[m] = Set(rows.map { rowParts($0).code })
            let spec = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", m + " · ")).firstMatch
            XCTAssertTrue(spec.exists, "\(m): 상세에 재료 표시가 없다")
            let dims = spec.label.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
            let limit = m == "DMC" ? 40 : 29
            XCTAssertLessThanOrEqual(dims.max() ?? 999, limit, "\(m): 무료 크기 한도를 넘었다 (\(spec.label))")
            if m == "DMC" { shot("DMC-detail") }
            deleteOpenPattern(); goHome()
        }
        XCTAssertTrue(codesByMaterial["Hama Midi"]!.isDisjoint(with: codesByMaterial["DMC"]!), "Hama 와 DMC 색번호가 같다")
    }

    /// 색 수를 줄이면 그 수 이하의 색으로 도안이 나온다.
    func testColorSliderLimitsColors() {
        openMakerWithFirstPhoto()
        let slider = app.sliders.firstMatch
        slider.adjust(toNormalizedSliderPosition: 0.0); sleep(2)
        let max = Int((slider.value as? String ?? "").components(separatedBy: CharacterSet.decimalDigits.inverted).joined()) ?? 0
        XCTAssertGreaterThan(max, 0)
        makeButton.tap()
        XCTAssertTrue(waitFor { self.summary() != nil })
        XCTAssertLessThanOrEqual(summary()!.colors, max, "색 수 \(max) 로 정했는데 더 많은 색이 나왔다")
        XCTAssertEqual(colorRows.count, summary()!.colors)
    }

    /// 배경 지우기를 켜면 비즈 수가 줄어든다(주인공만 남음).
    /// 주인공이 없는 사진이면 앱이 알려 주므로, 주인공을 찾는 사진이 나올 때까지 차례로 고른다.
    func testRemoveBackgroundReducesBeads() throws {
        for i in 0..<6 {
            photoIndex = i
            openMakerWithFirstPhoto()
            let before = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'cm'")).firstMatch.label
            app.swipeUp(); sleep(1)
            let sw = app.switches.firstMatch
            XCTAssertTrue(sw.isHittable, "배경 지우기 스위치가 보이지 않음")
            sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            _ = waitFor(30) { self.app.alerts.count > 0 || (self.app.switches.firstMatch.value as? String) == "1" }
            sleep(2)
            if app.alerts.count > 0 { app.alerts.buttons.firstMatch.tap(); sleep(1); goHome(); continue }
            XCTAssertEqual(app.switches.firstMatch.value as? String, "1", "배경 지우기가 켜지지도, 못 찾았다고 알리지도 않음")
            sleep(3)
            makeButton.tap(); XCTAssertTrue(waitFor(30) { self.summary() != nil })
            shot("bg-removed")
            let n = Int(before.components(separatedBy: "비즈 ")[1].components(separatedBy: "개")[0].replacingOccurrences(of: ",", with: ""))!
            XCTAssertLessThan(summary()!.total, n, "배경을 지웠는데 비즈 수가 줄지 않았다 (사진 \(i))")
            return
        }
        #if targetEnvironment(simulator)
        throw XCTSkip("시뮬레이터에서는 어느 사진에서도 주인공을 찾지 못한다 — 실기기에서 본다")
        #else
        XCTFail("어느 사진에서도 주인공을 찾지 못했다")
        #endif
    }

    /// 비즈 · 색상 · 기호 세 보기로 바꾸면 도안 그림이 실제로 바뀐다.
    func testThreeViewsChangePicture() {
        createPattern()
        let seg = app.buttons.allElementsBoundByIndex.filter { $0.frame.height == 32 && $0.frame.width > 120 && $0.frame.width < 140 }
        XCTAssertEqual(seg.count, 3, "보기 칸이 셋이 아니다")
        // 가로 사진이면 도안 판이 낮다(29×19 → 약 250pt)
        guard let img = app.images.allElementsBoundByIndex.first(where: { $0.isHittable && $0.frame.width > 300 && $0.frame.height > 200 }) else { return XCTFail("도안 그림을 찾지 못함") }
        var pics: [Data] = [img.screenshot().pngRepresentation]
        for i in [1, 2] {
            seg[i].tap(); sleep(2)
            XCTAssertTrue(seg[i].isSelected, "보기 \(i) 가 선택되지 않음")
            pics.append(img.screenshot().pngRepresentation); shot("view-\(i)")
        }
        XCTAssertNotEqual(pics[0], pics[1], "색상 보기로 바꿔도 그림이 같다")
        XCTAssertNotEqual(pics[1], pics[2], "기호 보기로 바꿔도 그림이 같다")
    }

    /// 한 색을 다른 색으로 바꾸면 목록에서 그 색이 사라지고 개수가 옮겨 간다. 전체 수는 그대로.
    func testReplaceColorMovesCount() {
        let s = createPattern()
        let before = colorRows.map(rowParts)
        colorRows[0].tap(); sleep(2)
        let sheetRows = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.minX == 20 && $0.frame.width > 380 && $0.label.contains(", ") && !$0.isSelected }
        XCTAssertFalse(sheetRows.isEmpty, "바꿀 색 후보가 없다")
        let targetCode = sheetRows[0].label.components(separatedBy: ", ")[0]
        sheetRows[0].tap(); sleep(3)
        let after = colorRows.map(rowParts)
        XCTAssertFalse(after.contains { $0.code == before[0].code }, "바꾼 색이 목록에 남아 있다")
        XCTAssertEqual(after.map(\.count).reduce(0, +), s.total, "색을 바꾼 뒤 전체 수가 달라졌다")
        let oldTarget = before.first { $0.code == targetCode }?.count ?? 0
        XCTAssertEqual(after.first { $0.code == targetCode }?.count, oldTarget + before[0].count, "옮겨 간 개수가 맞지 않다")
    }

    /// 색 바꾸기 창을 '취소' 로 닫으면 아무것도 바뀌지 않는다.
    func testReplaceColorCancelKeepsColors() {
        createPattern()
        let before = colorRows.map(\.label)
        colorRows[0].tap(); sleep(2)
        let cancel = app.navigationBars.allElementsBoundByIndex.last!.buttons.firstMatch
        cancel.tap(); sleep(2)
        XCTAssertEqual(colorRows.map(\.label), before, "취소했는데 색 목록이 바뀌었다")
    }

    /// 색 바꾸기 창을 아래로 쓸어 닫으면 아무것도 바뀌지 않는다.
    func testReplaceColorSwipeDismissKeepsColors() {
        createPattern()
        let before = colorRows.map(\.label)
        colorRows[0].tap(); sleep(2)
        let code = rowPartsCode(before[0])
        let bar = app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS %@", code)).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "색 바꾸기 창이 열리지 않음")
        // 창 맨 위(제목 줄)를 잡고 아래로 끈다 — 목록 칸은 건드리지 않는다
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        sleep(2)
        if !bar.exists {
            shot("after-swipe-dismiss")
            XCTAssertEqual(colorRows.map(\.label), before, "색 바꾸기 창을 쓸어 닫았는데 색이 바뀌었다")
        } else { XCTFail("쓸어내려도 창이 닫히지 않음") }
    }

    func rowPartsCode(_ label: String) -> String { label.components(separatedBy: ", ")[1] }

    /// 무료 사용자가 보드 4장 이상을 고르면 Plus 안내(페이월)가 뜬다.
    func testFreeLargerSizeOpensPaywall() {
        openMakerWithFirstPhoto()
        let locked = app.buttons.matching(NSPredicate(format: "value == 'Plus'")).firstMatch
        XCTAssertTrue(locked.exists, "잠긴 크기 칸이 없다")
        locked.tap(); sleep(3)
        XCTAssertTrue(paywallShown, "잠긴 크기를 눌렀는데 Plus 안내가 뜨지 않았다")
    }

    /// 무료 사용자가 인쇄용 PDF 를 누르면 Pro 안내가 뜬다(내보내지 않는다).
    func testPDFAsksForPro() {
        createPattern()
        app.buttons.matching(NSPredicate(format: "label ENDSWITH 'PRO'")).firstMatch.tap(); sleep(3)
        XCTAssertTrue(paywallShown, "PDF 를 눌렀는데 Pro 안내가 뜨지 않았다")
    }

    /// 이미지 공유를 누르면 공유 시트가 뜬다(보내지는 않는다).
    func testShareImageOpensShareSheet() {
        createPattern()
        app.buttons["이미지 공유"].tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10) || app.collectionViews.cells.count > 3, "공유 시트가 뜨지 않음")
        shot("share-sheet")
    }

    /// 구매 목록 복사: 눌러도 죽지 않는다. 클립보드 내용은 시험 러너가 다른 앱의 클립보드를 읽을 수 없어 사람이 본다.
    func testCopyShoppingList() throws {
        createPattern()
        app.buttons["구매 목록 복사"].tap(); sleep(2)
        XCTAssertEqual(app.state, .runningForeground)
        throw XCTSkip("클립보드 내용은 iOS 가 시험 러너에게 보여 주지 않아 자동으로 못 본다 — 사람이 메모 앱에 붙여 확인")
    }

    /// 무료는 도안 3개까지 보관. 4번째는 '저장되지 않았어요' 로 보여 주고, 보관된 것은 다시 켜도 3개다.
    func testFreeKeepsThreePatterns() {
        for _ in 0..<3 { createPattern(); goHome() }
        XCTAssertEqual(patternCards.count, 3)
        createPattern()
        shot("fourth-pattern")
        goHome()
        XCTAssertEqual(patternCards.count, 3, "무료인데 4번째 도안이 보관됐다")
        relaunch()
        XCTAssertEqual(patternCards.count, 3, "다시 켠 뒤 보관 수가 3이 아니다")
    }
}
