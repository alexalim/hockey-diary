// 테스트 계층: Unit — 알림함 규칙: 고정 키, 연결 점검 조건, 목표 알림, 울린 예약 고르기.
import XCTest
@testable import HockeyCore

final class InboxRuleTests: XCTestCase {
    func testKeysAreStablePerEvent() {
        XCTAssertEqual(InboxRule.workoutKey("A"), InboxRule.workoutKey("A"))
        XCTAssertNotEqual(InboxRule.goalKey("g", done: false), InboxRule.goalKey("g", done: true), "마감 임박과 달성은 따로")
        let d = Date(timeIntervalSince1970: 1_790_000_000)
        XCTAssertEqual(InboxRule.reviewKey(kind: "week", start: d), "review-week-1790000000")
    }

    func testHealthCheckOnlyWhenRecordsExistButNoWorkoutsRead() {
        XCTAssertTrue(InboxRule.healthCheckDue(healthOn: true, workoutsRead14d: 0, sessions14d: 3))
        XCTAssertFalse(InboxRule.healthCheckDue(healthOn: false, workoutsRead14d: 0, sessions14d: 3), "연결 안 했으면 묻지 않는다")
        XCTAssertFalse(InboxRule.healthCheckDue(healthOn: true, workoutsRead14d: 2, sessions14d: 3), "운동이 읽히면 정상")
        XCTAssertFalse(InboxRule.healthCheckDue(healthOn: true, workoutsRead14d: 0, sessions14d: 0), "잠만 보려고 연결한 사람")
    }

    func testGoalKinds() {
        func p(_ s: GoalPlan.Status, left: Int) -> GoalPlan.Progress { .init(done: 3, target: 9, daysLeft: left, status: s) }
        XCTAssertEqual(InboxRule.goalKinds(p(.done, left: 10)), [.goalDone])
        XCTAssertEqual(InboxRule.goalKinds(p(.behind, left: 3)), [.goalDue])
        XCTAssertEqual(InboxRule.goalKinds(p(.onTrack, left: 0)), [.goalDue])
        XCTAssertEqual(InboxRule.goalKinds(p(.onTrack, left: 4)), [])
        XCTAssertEqual(InboxRule.goalKinds(p(.missed, left: 0)), [])
    }

    func testFiredPlans() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let plans = [InboxRule.Plan(id: "a", kind: "recordReminder", at: now.addingTimeInterval(-60), title: "t", body: "b"),
                     InboxRule.Plan(id: "b", kind: "teamReminder", at: now.addingTimeInterval(60), title: "t", body: "b")]
        XCTAssertEqual(InboxRule.fired(plans, now: now).map(\.id), ["a"])
        let data = try! JSONEncoder().encode(plans)
        XCTAssertEqual(try! JSONDecoder().decode([InboxRule.Plan].self, from: data), plans, "기기에 저장했다 다시 읽는다")
    }
}
