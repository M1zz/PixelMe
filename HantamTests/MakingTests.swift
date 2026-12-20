import XCTest
@testable import Hantam

final class MakingTests: XCTestCase {
    private var store: MakingStore!
    private let suite = "MakingTests"

    override func setUp() {
        UserDefaults().removePersistentDomain(forName: suite)
        store = MakingStore(defaults: UserDefaults(suiteName: suite)!)
    }

    /// 줄 수는 도안 높이를 넘지 않고, 도안마다 따로 남는다.
    func testRowsStayPerPatternAndInRange() {
        let a = UUID(), b = UUID()
        store.set(Making(id: a, title: "A", rows: 29, done: 12))
        store.set(Making(id: b, title: "B", rows: 10, done: 99))
        XCTAssertEqual(store.done(a), 12)
        XCTAssertEqual(store.current, Making(id: b, title: "B", rows: 10, done: 10))
        XCTAssertEqual(store.current?.isFinished, true)
    }

    func testDeletedPatternLeavesWidget() {
        let id = UUID()
        store.set(Making(id: id, title: "A", rows: 5, done: 2))
        store.forget(id)
        XCTAssertNil(store.current)
        XCTAssertEqual(store.done(id), 0)
    }
}
