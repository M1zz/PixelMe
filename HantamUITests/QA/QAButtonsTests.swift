import XCTest

/// 버튼: 주요 화면의 누를 수 있는 것을 눌러 반응 없음 · 죽음 · 막다른 화면을 잡는다.
/// 결제 확정 · 전체 삭제 · 바깥 링크 · 리뷰는 누르지 않는다.
final class QAButtonsTests: QABase {
    let skipWords = ["구매", "계속", "삭제", "결제", "리뷰", "복원", "구독", "응원", "평생", "연 구독", "Pro,", "Plus,"]

    override func setUp() { super.setUp(); launch() }

    func homeIsBack() -> Bool { goHome(); return settingsButton.isHittable }

    /// 홈의 타일마다: 눌렀을 때 새 화면이 뜨고, 홈으로 돌아올 수 있다.
    func testHomeTilesOpenAndReturn() {
        let tiles = app.buttons.allElementsBoundByIndex.filter { $0.frame.width > 180 && $0.frame.width < 200 && $0.frame.height > 120 }
        XCTAssertEqual(tiles.count, 4)
        let labels = tiles.map(\.label)
        for (i, l) in labels.enumerated() {
            let t = app.buttons.allElementsBoundByIndex.filter { $0.frame.width > 180 && $0.frame.width < 200 && $0.frame.height > 120 }[i]
            t.tap(); sleep(3)
            shot("tile-\(i)")
            XCTAssertEqual(app.state, .runningForeground, "\(l): 눌렀더니 앱이 죽었다")
            XCTAssertFalse(settingsButton.isHittable, "\(l): 눌러도 아무 화면도 뜨지 않았다")
            if l.hasPrefix("가져오기") {
                // 시스템 파일 고르기 — 취소로 닫는다
                let cancel = app.buttons.matching(NSPredicate(format: "label == '취소' OR identifier == 'Cancel'")).firstMatch
                if cancel.waitForExistence(timeout: 5) { cancel.tap(); sleep(1) }
            }
            XCTAssertTrue(homeIsBack(), "\(l): 홈으로 돌아갈 길이 없다")
        }
    }

    /// 픽셀 도구 화면마다 보이는 버튼을 하나씩 눌러 죽지 않는지 본다.
    func testPixelToolButtonsDontCrash() {
        var crashed: [String] = []
        let homeLabels = Set(app.buttons.allElementsBoundByIndex.map(\.label))
        for i in 0..<3 {
            let t = app.buttons.allElementsBoundByIndex.filter { $0.frame.width > 180 && $0.frame.width < 200 && $0.frame.height > 120 }[i]
            let tileName = t.label
            t.tap(); sleep(3)
            dumpTree("tool-\(i)")
            let snapshot = app.buttons.allElementsBoundByIndex.filter { $0.exists && !$0.frame.isEmpty && $0.frame.minY < 900 && $0.frame.minX >= 0 && $0.frame.maxX <= 430 }.map { ($0.identifier, $0.label, $0.frame) }
            var tapped = 0
            for (id, label, frame) in snapshot where tapped < 20 {
                if skipWords.contains(where: { label.contains($0) }) || frame.minY < 110 || homeLabels.contains(label) { continue }
                let e = app.buttons.allElementsBoundByIndex.first { $0.identifier == id && $0.label == label && !$0.frame.isEmpty && $0.frame.minX >= 0 && $0.frame.maxX <= 430 }
                guard e != nil else { continue }
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap(); tapped += 1; usleep(800_000)
                if app.state != .runningForeground {
                    crashed.append("\(tileName) › \(label.isEmpty ? id : label)")
                    shot("crash-\(i)-\(tapped)")
                    app.launch(); break
                }
                // 시트가 열렸으면 닫아 이 화면으로 돌아온다
                if app.alerts.count > 0 { app.alerts.buttons.firstMatch.tap() }
                if paywallShown { app.buttons.matching(identifier: "xmark").allElementsBoundByIndex.first { $0.frame.width >= 40 }?.tap(); sleep(1) }
            }
            shot("tool-\(i)-after")
            XCTAssertTrue(homeIsBack(), "\(tileName): 홈으로 돌아갈 길이 없다")
        }
        XCTAssertTrue(crashed.isEmpty, "눌렀더니 앱이 죽은 버튼: \(crashed)")
    }

    /// 설정의 안쪽 화면들이 열리고 돌아온다(바깥 링크 · 리뷰 · 결제 · 복원은 누르지 않음).
    func testSettingsRowsOpenAndReturn() {
        for row in ["Siri와 단축어", "백업 및 복원", "피드백 보내기", "한땀 Plus · Pro"] {
            settingsButton.tap(); sleep(2)
            let b = app.buttons[row]
            if !b.isHittable { app.swipeUp() }
            XCTAssertTrue(b.exists, "설정에 '\(row)' 이 없다")
            b.tap(); sleep(3)
            shot("settings-\(row)")
            XCTAssertEqual(app.state, .runningForeground, "\(row): 앱이 죽었다")
            XCTAssertFalse(app.buttons["백업 및 복원"].isHittable && app.buttons["Siri와 단축어"].isHittable, "\(row): 눌러도 반응이 없다")
            XCTAssertTrue(homeIsBack(), "\(row): 돌아갈 길이 없다")
        }
    }

    /// '고치기' 에서 빈칸(지우개)으로 칸을 지우면 전체 수가 줄고, 고치기를 끝내고 다시 열어도 그대로다.
    func testEditCellChangesCounts() {
        deleteAllPatterns()
        let s0 = createPattern()
        app.navigationBars.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.minX > 280 && $0.frame.minX < 340 }.first!.tap()
        sleep(2)
        let eraser = app.buttons.matching(identifier: "xmark").allElementsBoundByIndex.first { $0.isHittable && $0.frame.width == 36 }
        XCTAssertNotNil(eraser, "고치기 화면에 빈칸 칸이 없다")
        eraser!.tap(); sleep(1)
        let img = app.images.allElementsBoundByIndex.first { $0.isHittable && $0.frame.width > 300 && $0.frame.height > 250 }!
        for dx in [0.3, 0.5, 0.7] { img.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.4)).tap(); usleep(600_000) }
        sleep(1); shot("edit-after-tap")
        let s1 = summary()!
        XCTAssertLessThan(s1.total, s0.total, "빈칸으로 칸을 눌렀는데 전체 수가 줄지 않았다 (\(s0.total) → \(s1.total))")
        // 고치기 끝내기(오른쪽 위 체크)
        app.navigationBars.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.minX > 280 && $0.frame.minX < 340 }.first!.tap(); sleep(2)
        goHome()
        patternCards.firstMatch.tap()
        XCTAssertTrue(waitFor { self.summary() != nil })
        XCTAssertEqual(summary()!.total, s1.total, "고친 내용이 다시 열었을 때 남지 않았다")
    }
}
