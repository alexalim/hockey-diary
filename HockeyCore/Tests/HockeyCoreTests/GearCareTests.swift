// 테스트 계층: Unit — 연습 뒤 장비 정리 체크를 최근 기록에서 세는 규칙.
import XCTest
@testable import HockeyCore

final class GearCareTests: XCTestCase {
    func testCountsOnlyRecordsWhereChecklistWasUsed() {
        let h: [[String]] = [["wipeBlades", "dryGear"], [], ["dryGear"], ["wipeBlades"], []]
        let r = GearCare.recentCount(.wipeBlades, history: h)
        XCTAssertEqual(r.done, 2); XCTAssertEqual(r.of, 3, "체크를 안 쓴 기록은 분모에서 뺀다")
        XCTAssertEqual(GearCare.recentText(.dryGear, history: h), "최근 3번 중 2번")
        XCTAssertNil(GearCare.recentText(.softGuards, history: [[], []]), "한 번도 안 썼으면 표시 없음")
    }

    func testLooksAtRecentOnly() {
        let h: [[String]] = Array(repeating: ["wipeBlades"], count: 3) + Array(repeating: ["dryGear"], count: 20)
        XCTAssertEqual(GearCare.recentText(.wipeBlades, history: h, last: 10), "최근 10번 중 3번")
    }

    func testTitlesSayWhat() {
        for c in GearCare.allCases { XCTAssertFalse(c.title.isEmpty); XCTAssertFalse(c.why.isEmpty) }
    }
}
