// 테스트 계층: Unit — 첫 화면에서 고른 '얼마나 자주'가 퀘스트 기본 목표를 정한다(직접 정한 목표는 앱 쪽에서 늘 먼저).
import XCTest
@testable import HockeyCore

final class QuestFrequencyTests: XCTestCase {
    func testMonthlyTargetFollowsFrequencyBeforeLevel() {
        XCTAssertEqual(Quest.monthlyTarget(level: .seasoned, frequency: .monthlyOnce), 1, "한 달 1번 하는 사람에게 8회는 못 이루는 목표")
        XCTAssertEqual(Quest.monthlyTarget(level: .starter, frequency: .weekly3Plus), 12)
        XCTAssertEqual(Quest.monthlyTarget(level: nil, frequency: .weekly1To2), 6)
        XCTAssertEqual(Quest.monthlyTarget(level: nil, frequency: .monthly2To3), 3)
        XCTAssertEqual(Quest.monthlyTarget(level: nil, frequency: .fewPerYear), 1)
        // 횟수를 안 정했으면 예전처럼 레벨 기준.
        XCTAssertEqual(Quest.monthlyTarget(level: .growing, frequency: nil), 6)
        XCTAssertEqual(Quest.monthlyTarget(level: .growing), 6)
    }

    func testRareSkatersGetNoWeeklyIceQuests() {
        // 한 달에 몇 번 타는 사람에게 '이번 주 하키 기록·총 N분 타기'는 거의 매주 못 채운다.
        let week = Quest.week(containing: Date(timeIntervalSince1970: 1_790_000_000))
        for f in [PlayFrequency.monthly2To3, .monthlyOnce, .fewPerYear] {
            for w in 0..<6 {
                let start = week.start.addingTimeInterval(Double(w) * 7 * 86400)
                let kinds = Quest.weekly(weekStart: start, level: .growing, frequency: f).map(\.kind)
                XCTAssertEqual(kinds.count, 3, "\(f) 주 \(w)")
                XCTAssertFalse(kinds.contains(.sessions) || kinds.contains(.minutes), "\(f) 주 \(w): \(kinds)")
            }
        }
        // 매주 타는 사람은 그대로 다섯 종류에서 돈다.
        XCTAssertEqual(Quest.kinds(for: .hockey, frequency: .weekly1To2), Quest.kinds(for: .hockey))
        // 데일리 기록은 횟수와 무관하게 일기·몸 상태만.
        XCTAssertEqual(Quest.kinds(for: .daily, frequency: .monthlyOnce), Quest.kinds(for: .daily))
    }

    func testTargetReasonSaysWhereTheNumberCameFrom() {
        XCTAssertEqual(Quest.targetReason(level: .growing, frequency: .weekly1To2),
                       "'일주일에 1~2번'을 골라서 한 달 6회가 기본이에요. 바꿔도 돼요.")
        XCTAssertEqual(Quest.targetReason(level: .growing, frequency: nil), "중급은 한 달 6회가 기본이에요. 바꿔도 돼요.")
        XCTAssertEqual(Quest.targetReason(level: nil, frequency: nil), "하키를 얼마나 자주 하는지 정하면 목표도 거기에 맞춰져요. 지금은 한 달 4회예요.")
    }
}
