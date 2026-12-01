// 테스트 계층: Unit — 비시즌 슛 연습 개수·종류·자신감 요약.
import XCTest
@testable import HockeyCore

final class ShotPracticeTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private func d(_ day: Int, _ h: Int = 10) -> Date { cal.date(from: DateComponents(year: 2026, month: 7, day: day, hour: h))! }

    func testSummaryCountsByTypeAndAveragesConfidencePerDay() {
        let e: [ShotPractice.Entry] = [
            .init(key: "shot-wrist", amount: 50, at: d(1), confidence: 3),
            .init(key: "shot-snap", amount: 20, at: d(1), confidence: 3),   // 같은 날은 자신감 한 번
            .init(key: "shot-wrist", amount: 30, at: d(2), confidence: 5),
            .init(key: "stop-lines", amount: 10, at: d(2), confidence: nil), // 슛이 아닌 드릴은 무시
            .init(key: "shot-slap", amount: 0, at: d(2), confidence: nil),   // 0개 종류는 안 보인다
        ]
        let s = ShotPractice.summary(e, since: d(1, 0), calendar: cal)
        XCTAssertEqual(s.total, 100)
        XCTAssertEqual(s.byType.map(\.0), [.wrist, .snap])
        XCTAssertEqual(s.byType.map(\.1), [80, 20])
        XCTAssertEqual(s.confidence, 4.0, "날마다 한 값: (3+5)/2")
        XCTAssertEqual(s.days, 2)
    }

    func testSinceFiltersOldEntries() {
        let e: [ShotPractice.Entry] = [.init(key: "shot-wrist", amount: 50, at: d(1), confidence: nil)]
        let s = ShotPractice.summary(e, since: d(5), calendar: cal)
        XCTAssertEqual(s.total, 0); XCTAssertNil(s.confidence); XCTAssertEqual(s.days, 0)
    }

    func testKeysDoNotCollideWithDrills() {
        for t in ShotPractice.allCases {
            XCTAssertNil(DrillCatalog.drill(t.drillKey), "\(t.drillKey)가 드릴 키와 겹친다")
            XCTAssertEqual(ShotPractice.from(drillKey: t.drillKey), t)
            if !t.skillName.isEmpty { XCTAssertNotNil(SkillGuide.summary(for: t.skillName), "\(t.skillName)는 기술 사전에 없다") }
        }
        XCTAssertEqual(ShotPractice.confidenceText(4), "잘 맞았어요")
    }
}
