import XCTest

/// 지난번에 못 본 것: 영어 화면에서 이름 · 색 바꾸기, 천 카운트별 완성 크기, 크기 바꾸기.
final class QAMoreTests: QABase {

    /// 영어 화면에서도 이름을 바꾸면 홈에 남고, 다시 켜도 그대로다.
    func testEnglishRenameSurvivesRelaunch() {
        lang = "en"; locale = "en_US"
        launch(); deleteAllPatterns(); createPattern()
        openMoreMenu()
        app.buttons.matching(identifier: "pencil").firstMatch.tap(); sleep(1)
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "이름 입력 칸이 없다")
        field.clearAndType("QAfox")
        app.alerts.buttons["Save"].tap(); sleep(2)
        XCTAssertEqual(app.alerts.count, 0, "Save 를 눌렀는데 이름 창이 닫히지 않았다")
        goHome(); relaunch()
        XCTAssertTrue(patternCards.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(patternCards.firstMatch.label.hasPrefix("QAfox,"), "다시 켠 뒤 이름: \(patternCards.firstMatch.label)")
    }

    /// 영어 화면에서 색을 바꾸면 그 색이 빠지고 전체 수는 그대로다.
    func testEnglishReplaceColor() {
        lang = "en"; locale = "en_US"
        launch(); deleteAllPatterns()
        let s = createPattern()
        let before = colorRows.map(rowParts)
        colorRows[0].tap(); sleep(2)
        let cand = app.buttons.allElementsBoundByIndex.first { $0.isHittable && $0.frame.minX == 20 && $0.frame.width > 380 && $0.label.contains(", ") && !$0.isSelected }
        XCTAssertNotNil(cand, "바꿀 색 후보가 없다")
        cand!.tap(); sleep(3)
        let after = colorRows.map(rowParts)
        XCTAssertFalse(after.contains { $0.code == before[0].code }, "바꾼 색이 목록에 남아 있다")
        XCTAssertEqual(after.map(\.count).reduce(0, +), s.total, "전체 수가 달라졌다")
    }

    func record(_ n: String) { shot(n); dumpTree(n) }

    /// 줄 세기: + 를 세 번 누르면 3줄이 되고, 강제로 끄고 다시 켜도 3줄이다. - 를 누르면 2줄.
    func testRowCounterSurvivesRelaunch() {
        launch(); deleteAllPatterns(); createPattern()
        // 뒤에 남은 '새 도안' 화면의 크기 조절기(긴 변)와 헷갈리지 않게 "줄" 로 찾는다
        var st: XCUIElement { app.steppers.matching(NSPredicate(format: "label CONTAINS '줄 중'")).firstMatch }
        XCTAssertTrue(st.waitForExistence(timeout: 5), "줄 세기가 없다")
        for _ in 0..<3 { st.buttons["Increment"].tap(); usleep(500_000) }
        XCTAssertEqual(st.value as? String, "3")
        record("rows-3")
        goHome(); relaunch(); record("rows-home")
        patternCards.firstMatch.tap()
        XCTAssertTrue(waitFor { self.summary() != nil })
        XCTAssertEqual(st.value as? String, "3", "다시 켠 뒤 줄 수가 남지 않았다")
        st.buttons["Decrement"].tap(); sleep(1)
        XCTAssertEqual(st.value as? String, "2")
    }

    /// 설정의 나머지 줄이 열리고 돌아온다. 결제 확정은 누르지 않는다.
    func testMoreSettingsRows() {
        continueAfterFailure = true
        launch()
        for row in ["개발자 응원하기", "선물하기", "선물 코드 입력", "함께 쓰는 앱", "내 데이터는 어디에", "앞으로 만들 기능", "백업 및 복원", "Siri와 단축어"] {
            settingsButton.tap(); sleep(2)
            let b = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", row, row + ",")).firstMatch
            for _ in 0..<3 where !(b.exists && b.frame.midY < 850 && b.frame.midY > 130) { app.swipeUp(velocity: .slow); sleep(1) }
            XCTAssertTrue(b.exists, "설정에 '\(row)' 이 없다")
            guard b.exists else { goHome(); continue }
            b.tap(); sleep(3); record("row-\(row)")
            XCTAssertEqual(app.state, .runningForeground, "\(row): 앱이 죽었다")
            goHome()
            XCTAssertTrue(settingsButton.isHittable, "\(row): 돌아갈 길이 없다")
            if !settingsButton.isHittable { launch() }
        }
    }

    /// 십자수(DMC) 만들기 화면의 천 카운트를 본다.
    func testRecordFabricAndPhotoGrid() {
        launch()
        openMakerWithFirstPhoto()
        app.buttons["DMC"].tap(); sleep(2); app.swipeUp(); sleep(1); record("maker-dmc")
    }

    func tile(_ i: Int) -> XCUIElement {
        app.buttons.allElementsBoundByIndex.filter { $0.frame.width > 180 && $0.frame.width < 200 && $0.frame.height > 120 }[i]
    }

    /// 픽셀 도구 안쪽 화면을 기록한다.
    func testRecordPixelTools() {
        continueAfterFailure = true
        launch()
        tile(0).tap(); sleep(8); record("pix-0")
        let p = app.descendants(matching: .any).matching(identifier: "PXGGridLayout-Info").element(boundBy: 0)
        if p.exists { p.tap(); sleep(5); record("pix-1") }
        app.terminate(); launch()
        tile(1).tap(); sleep(3)
        app.buttons["해바라기, 8x8"].tap(); sleep(3); record("trace-1")
        app.terminate(); launch()
        tile(2).tap(); sleep(2)
        app.buttons["8×8"].tap(); app.buttons["생성"].tap(); sleep(3); record("draw-1")
    }

    /// 천 카운트를 바꾸면 완성 크기가 그만큼 달라진다(칸 수 ÷ 카운트 × 2.54cm).
    func testFabricCountChangesFinishedSize() {
        launch(); openMakerWithFirstPhoto()
        app.buttons["DMC"].tap(); sleep(2); app.swipeUp(); sleep(1)
        for c in [11, 14, 16, 18] {
            app.buttons["\(c)카운트"].tap(); sleep(2)
            let l = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '완성 크기' AND label CONTAINS 'cm'")).firstMatch.label
            let n = l.components(separatedBy: CharacterSet(charactersIn: "0123456789.").inverted).compactMap(Double.init)
            XCTAssertEqual(max(n[0], n[1]), 40.0 / Double(c) * 2.54, accuracy: 0.11, "\(c)카운트: \(l)")
        }
    }

    /// 무료 한도에 닿은 4번째 도안을 '가장 오래된 도안 자리에 저장' 하면 보관되고, 가장 오래된 것이 빠진다.
    func testReplaceOldestAtFreeLimit() {
        launch(); deleteAllPatterns()
        for _ in 0..<3 { createPattern(); goHome() }
        let before = Set(patternCards.allElementsBoundByIndex.map(\.label))
        createPattern(material: "Hama Midi")
        let b = app.buttons.matching(NSPredicate(format: "label CONTAINS '가장 오래된 도안 자리에'")).firstMatch
        XCTAssertTrue(b.exists, "한도에 닿았는데 이어 쓰는 길이 없다")
        b.tap(); sleep(2); shot("limit-after-replace"); dumpTree("limit-after-replace")
        app.buttons["지우고 저장"].firstMatch.tap(); sleep(2)   // 앱이 한 번 더 묻는다
        goHome(); relaunch()
        let after = patternCards.allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(after.count, 3)
        XCTAssertTrue(after.contains { $0.contains("Hama Midi") }, "새 도안이 보관되지 않았다: \(after) / 전: \(before)")
    }

    /// 릴리즈 노트 2026.52.1: "설정에서 친구에게 앱을 소개할 수 있어요" — 설정 첫 화면을 끝까지 훑어 찾는다.
    func testSettingsHasTellAFriend() {
        launch(); settingsButton.tap(); sleep(2)
        var labels = Set<String>()
        for i in 0..<5 {
            labels.formUnion(app.buttons.allElementsBoundByIndex.map(\.label)); shot("friend-\(i)")
            app.swipeUp(velocity: .slow); sleep(1)
        }
        XCTAssertTrue(labels.contains { $0.contains("친구") || $0.contains("소개") || $0.contains("추천") || $0.contains("앱 공유") }, "설정에 친구에게 앱을 소개하는 줄이 없다: \(labels.sorted())")
    }

    /// 미리 써 보기를 켜면 다시 켠 뒤에도 켜져 있고, 새 디자인에서도 도안을 만들 수 있다. 끝나면 끈다.
    func testPreviewDesignSwitchSurvivesRelaunch() {
        func open() -> XCUIElement {
            // 새 디자인의 홈에서는 설정이 왼쪽 위 더 보기 메뉴 안에 있다
            if settingsButton.exists { settingsButton.tap() }
            else { app.buttons["더 보기"].firstMatch.tap(); sleep(1); app.buttons["설정"].firstMatch.tap() }
            sleep(2); app.swipeUp(); sleep(1); app.buttons["앞으로 만들 기능"].tap(); sleep(2)
            return app.switches["미리 써 보기"].firstMatch
        }
        launch()
        var sw = open()
        XCTAssertEqual(sw.value as? String, "0")
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(2)
        XCTAssertEqual(sw.value as? String, "1", "스위치가 켜지지 않음")
        relaunch(); record("new-design-home")
        XCTAssertFalse(settingsButton.exists, "미리 써 보기를 켜고 다시 켰는데 홈이 그대로다")
        sw = open()
        XCTAssertEqual(sw.value as? String, "1", "다시 켠 뒤 설정이 남지 않았다")
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(1)
        XCTAssertEqual(sw.value as? String, "0")
        relaunch()
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "스위치를 끄고 다시 켰는데 원래 홈으로 돌아오지 않는다")
    }

    /// 지금 백업 → 도안을 지움 → 그 백업으로 되살리면 도안이 돌아온다.
    func testBackupRestoresDeletedPattern() {
        launch(); deleteAllPatterns(); createPattern(); goHome()
        func open() { settingsButton.tap(); sleep(2); app.swipeUp(); sleep(1); app.buttons["백업 및 복원"].tap(); sleep(2) }
        open(); app.buttons["지금 백업"].tap(); sleep(3); record("backup-1")
        if app.alerts.count > 0 { app.alerts.buttons.firstMatch.tap(); sleep(1) }
        goHome(); deleteAllPatterns()
        open()
        let item = app.buttons.matching(NSPredicate(format: "label MATCHES '.*20[0-9]{2}\\.[0-9]+\\.[0-9]+.*'")).firstMatch
        XCTAssertTrue(item.exists, "백업 목록이 비어 있다"); item.tap(); sleep(2); record("backup-2")
        let yes = app.alerts.buttons.allElementsBoundByIndex.last ?? app.sheets.buttons.firstMatch
        if yes.exists { yes.tap() } else { app.buttons.matching(NSPredicate(format: "label CONTAINS '되살리' OR label CONTAINS '복원하'")).firstMatch.tap() }
        sleep(4); record("backup-3")
        if app.alerts.count > 0 { app.alerts.buttons.firstMatch.tap(); sleep(1) }
        if app.state != .runningForeground { app.launch(); sleep(2) }
        goHome(); relaunch(); record("backup-4")
        XCTAssertEqual(patternCards.count, 1, "백업으로 되살렸는데 도안이 돌아오지 않았다")
    }

    // MARK: 픽셀 도구

    func newCanvas() { launch(); tile(2).tap(); sleep(2); app.buttons["8×8"].tap(); app.buttons["생성"].tap(); sleep(3) }
    func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }

    /// 자유 그리기: 그리면 그림이 바뀌고, 실행 취소하면 처음 그림으로 돌아온다. 도형 도구를 한 줄로 끌어도 죽지 않는다.
    func testDrawUndoAndShapes() {
        newCanvas()
        func pic() -> Data { app.screenshot().image.cropped(CGRect(x: 160, y: 380, width: 110, height: 110)) }
        let blank = pic()
        at(200, 420).tap(); sleep(1)
        XCTAssertNotEqual(pic(), blank, "연필로 눌러도 그려지지 않는다")
        let undo = app.buttons.matching(identifier: "arrow.uturn.backward").firstMatch
        XCTAssertTrue(undo.isEnabled); undo.tap(); sleep(1)
        XCTAssertEqual(pic(), blank, "실행 취소해도 처음으로 돌아오지 않는다")
        for t in ["직선", "사각형", "원"] {
            let b = app.buttons[t]; if b.frame.maxX > 425 { at(380, 860).press(forDuration: 0.05, thenDragTo: at(120, 860)); sleep(1) }
            b.tap(); sleep(1)
            at(175, 430).press(forDuration: 0.1, thenDragTo: at(250, 430)); sleep(1)
            XCTAssertEqual(app.state, .runningForeground, "\(t) 을 한 줄로 끌었더니 죽었다")
            XCTAssertNotEqual(pic(), blank, "\(t) 이 그려지지 않는다")
            undo.tap(); sleep(1)
        }
        record("shapes")
    }

    /// 레이어 · 애니메이션 · 내보내기 · 더 보기 · 닫기 를 눌러 무엇이 나오는지 기록한다.
    func testRecordEditorPanels() {
        continueAfterFailure = true
        for (n, id) in [("layers", "square.3.layers.3d"), ("anim", "film"), ("export", "square.and.arrow.up"), ("close", "xmark")] {
            newCanvas(); at(200, 420).tap(); sleep(1)
            app.buttons.matching(identifier: id).firstMatch.tap(); sleep(3); record("ed-\(n)")
            app.terminate()
        }
        newCanvas(); app.buttons["더 보기"].firstMatch.tap(); sleep(2); record("ed-more"); app.terminate()
    }

    /// 사진 픽셀화: 사진을 고르면 픽셀 그림 화면이 뜬다. 화면을 기록한다.
    func testRecordPixelate() {
        continueAfterFailure = true
        launch(); tile(0).tap()
        let p = samplePhoto(photoIndex)
        XCTAssertTrue(p.waitForExistence(timeout: 15)); p.tap(); sleep(3); record("px-crop")
        at(405, 860).tap(); sleep(5); record("px-main")
        app.swipeUp(); sleep(1); record("px-main-2")
    }

    /// 사진 픽셀화: '픽셀화' 를 누르면 픽셀 그림이 나오고, 거기서 보이는 팔레트 · 필터를 기록한다.
    func testPixelateMakesPixelArt() {
        launch(); tile(0).tap()
        let p = samplePhoto(photoIndex)
        XCTAssertTrue(p.waitForExistence(timeout: 15)); p.tap(); sleep(3)
        at(385, 860).tap(); sleep(4)
        let go = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '픽셀화'")).firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 10), "사진을 골랐는데 변환 화면이 뜨지 않음")
        go.tap(); sleep(6); record("px-result")
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertFalse(go.isHittable, "픽셀화를 눌러도 다음 화면으로 가지 않는다")
        app.swipeUp(); sleep(1); record("px-result-2")
    }

    /// 레이어를 더하면 둘이 되고, 그리던 그림(1번 프레임)에 둘을 더하면 3프레임이 되며, 어니언 스킨이 켜진다.
    func testLayersAndAnimationFrames() {
        newCanvas(); at(200, 420).tap(); sleep(1)
        app.buttons.matching(identifier: "square.3.layers.3d").firstMatch.tap(); sleep(2)
        at(372, 469).tap(); sleep(2); record("layers-2")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '레이어 2'")).firstMatch.exists, "+ 를 눌러도 레이어가 늘지 않는다")
        app.buttons.matching(identifier: "닫기").allElementsBoundByIndex.last { $0.isHittable && $0.frame.minY > 400 }?.tap(); sleep(2)
        app.buttons.matching(identifier: "film").firstMatch.tap(); sleep(2)
        let add = app.buttons.matching(NSPredicate(format: "label CONTAINS '추가'")).firstMatch
        add.tap(); sleep(1); add.tap(); sleep(1)
        let sw = app.switches.firstMatch
        sw.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(1); record("frames-2")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '3프레임'")).firstMatch.exists, "그리던 그림(1번)에 프레임을 둘 더했는데 3프레임이 아니다")
        XCTAssertEqual(sw.value as? String, "1", "어니언 스킨이 켜지지 않는다")
    }

    /// 스토어는 주간 · 월간 · 연간 · 평생을 약속한다. 요금제 화면에서 네 가지가 모두 보인다(결제는 누르지 않음).
    func testPaywallOffersAllPeriods() {
        launch(); settingsButton.tap(); sleep(2); app.buttons["한땀 Plus · Pro"].tap(); sleep(3)
        app.swipeUp(); sleep(1)
        app.buttons.matching(NSPredicate(format: "label CONTAINS '다른 기간 보기'")).firstMatch.tap(); sleep(2); record("periods")
        let all = app.descendants(matching: .any).allElementsBoundByIndex.map(\.label).joined(separator: "|")
        for w in ["주 구독", "월 구독", "연 구독", "평생"] { XCTAssertTrue(all.contains(w) || all.contains(w.replacingOccurrences(of: " ", with: "간 ")), "요금제에 '\(w)' 이 없다") }
    }

    /// 한국어 화면의 알림 단추는 한국어여야 한다(앱의 다른 알림은 모두 '확인').
    func testNoSubjectAlertButtonIsKorean() throws {
        photoIndex = 0
        launch(); openMakerWithFirstPhoto(); app.swipeUp(); sleep(1)
        app.switches.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        guard waitFor(30, { self.app.alerts.count > 0 }) else { throw XCTSkip("이 사진에서는 주인공을 찾아 알림이 뜨지 않았다") }
        XCTAssertEqual(app.alerts.buttons.firstMatch.label, "확인", "한국어 알림의 단추가 번역되지 않았다")
    }

    /// 이미 쓸 수 있는 기능(줄 진행률 · 선물하기 · 백업)은 '최근에 나왔어요' 보다 위(만들고 있어요 · 다음에 만들어요)에 있으면 안 된다.
    func testRoadmapDoesNotListReleasedFeaturesAsComing() {
        launch(); settingsButton.tap(); sleep(2); app.swipeUp(); sleep(1); app.buttons["앞으로 만들 기능"].tap(); sleep(3)
        record("roadmap")
        XCTAssertTrue(app.staticTexts["만들고 있어요"].exists, "앞으로 만들 기능 화면이 뜨지 않음")
        // 목록이 길어 '최근에 나왔어요' 는 내려야 나온다. 그 제목이 나올 때까지 내리며 그 위에 있던 이름을 모은다
        let names = ["도안 진행률", "Pro 선물하기", "백업과 내보내기"]
        var coming = Set<String>()
        let released = app.staticTexts["최근에 나왔어요"].firstMatch
        for i in 0..<8 {
            let releasedY = released.exists ? released.frame.minY : .infinity
            for n in names { let t = app.staticTexts[n].firstMatch; if t.exists && t.frame.minY < releasedY { coming.insert(n) } }
            if released.exists { break }
            app.swipeUp(velocity: .slow); sleep(1); record("roadmap-\(i + 2)")
        }
        XCTAssertTrue(released.exists, "'최근에 나왔어요' 를 찾지 못해 견줄 수 없다")
        XCTAssertTrue(coming.isEmpty, "이미 나온 기능이 앞으로 만들 것으로 적혀 있다: \(coming)")
    }

    /// 픽셀화 결과는 사진으로 가득 차야 한다: 위 · 아래 · 왼쪽 · 오른쪽 가장자리 칸이 모두 같은 회색이면 사진에 없던 테두리다.
    func testPixelateHasNoBorder() {
        launch(); tile(0).tap()
        let p = samplePhoto(1)   // 폭포: 위는 하늘, 아래는 풀
        XCTAssertTrue(p.waitForExistence(timeout: 15)); p.tap(); sleep(3)
        at(385, 860).tap(); sleep(4)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '픽셀화'")).firstMatch.tap(); sleep(6)
        shot("pixelate-border")
        let img = app.screenshot().image
        let edges = [(215, 180), (215, 510), (50, 345), (380, 345)].map { img.rgb(x: $0.0, y: $0.1) }
        // 네 가장자리의 색이 채널마다 10 안쪽으로 같으면 사진이 아니라 테두리다
        let spread = (0..<3).map { c in edges.map { $0[c] }.max()! - edges.map { $0[c] }.min()! }.max()!
        XCTAssertGreaterThan(spread, 10, "픽셀화한 그림 둘레에 사진에 없던 테두리가 있다: \(edges)")
    }

    /// 크기 · 필터를 바꿔 가며 픽셀화 결과의 가장자리를 기록한다.
    func testRecordPixelateEdges() {
        launch(); tile(0).tap()
        let p = samplePhoto(1)
        XCTAssertTrue(p.waitForExistence(timeout: 15)); p.tap(); sleep(3)
        at(385, 860).tap(); sleep(4); record("edge-source")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '픽셀화'")).firstMatch.tap(); sleep(6); record("edge-16")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '8x8'")).firstMatch.tap(); sleep(3); record("edge-8")
        app.buttons["필터"].firstMatch.tap(); sleep(2); record("edge-filter")
        app.buttons["팔레트"].firstMatch.tap(); sleep(2); record("edge-palette")
    }
}

private extension UIImage {
    /// 화면 한 점(pt)의 색 0~255
    func rgb(x: CGFloat, y: CGFloat) -> [Int] {
        let k = CGFloat(cgImage!.width) / 430
        let dot = cgImage!.cropping(to: CGRect(x: x * k, y: y * k, width: 1, height: 1))!
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(dot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return px[0..<3].map(Int.init)
    }

    /// 화면의 한 자리(pt)만 잘라 비교용 자료로
    func cropped(_ r: CGRect) -> Data {
        let k = CGFloat(cgImage!.width) / 430
        return UIImage(cgImage: cgImage!.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k))!).pngData()!
    }
}
