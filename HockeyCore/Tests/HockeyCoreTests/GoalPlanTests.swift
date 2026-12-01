// 테스트 계층: Unit — 잴 수 있는 목표(기간 안 횟수)의 진척·상태·문구.
import XCTest
@testable import HockeyCore

final class GoalPlanTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private func d(_ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 19))! }

    func testDeadlineIsInclusiveWeeks() {
        // 12/1 시작 3주 → 12/21(21일째)
        let end = GoalPlan.deadline(start: d(1), weeks: 3, calendar: cal)
        XCTAssertEqual(cal.component(.day, from: end), 21)
    }

    func testCountsOnlyInsideWindowAndReportsStatus() {
        let end = GoalPlan.deadline(start: d(1), weeks: 3, calendar: cal)
        let dates = [d(1), d(3), d(5), d(25)]   // 25일은 기간 밖
        let p = GoalPlan.progress(doneDates: dates, target: 9, start: d(1), deadline: end, now: d(7), calendar: cal)
        XCTAssertEqual(p.done, 3)
        XCTAssertEqual(p.daysLeft, 14)
        XCTAssertEqual(p.status, .onTrack, "7일째 기대치 floor(9×7/21)=3")
        XCTAssertEqual(GoalPlan.text(p), "9번 중 3번 · 14일 남음")
    }

    func testBehindDoneMissed() {
        let end = GoalPlan.deadline(start: d(1), weeks: 3, calendar: cal)
        let behind = GoalPlan.progress(doneDates: [d(1)], target: 9, start: d(1), deadline: end, now: d(14), calendar: cal)
        XCTAssertEqual(behind.status, .behind)
        XCTAssertEqual(GoalPlan.hint(behind), "남은 7일 동안 8번 더 하면 채워요.")
        let done = GoalPlan.progress(doneDates: Array(repeating: d(2), count: 9), target: 9, start: d(1), deadline: end, now: d(10), calendar: cal)
        XCTAssertEqual(done.status, .done); XCTAssertEqual(done.fraction, 1)
        let missed = GoalPlan.progress(doneDates: [d(2)], target: 9, start: d(1), deadline: end, now: d(22), calendar: cal)
        XCTAssertEqual(missed.status, .missed)
        XCTAssertEqual(GoalPlan.text(missed), "9번 중 1번 · 기간이 끝났어요")
    }

    func testFirstDayIsNotBehind() {
        let end = GoalPlan.deadline(start: d(1), weeks: 3, calendar: cal)
        let p = GoalPlan.progress(doneDates: [], target: 9, start: d(1), deadline: end, now: d(1), calendar: cal)
        XCTAssertEqual(p.status, .onTrack, "시작한 날부터 모자라다고 하지 않는다")
    }
}
