// 테스트 계층: Unit — 앱이 HockeyCore를 쓰는 방식 그대로(@testable 없이) 만들 수 있는지.
// 다른 시험은 @testable이라 internal 생성자도 보여서, 앱에서만 깨지는 것(Due 생성자)을 로컬에서 못 잡았다.
import XCTest
import HockeyCore

final class PublicAPITests: XCTestCase {
    func testAppFacingInitializersArePublic() {
        let now = Date()
        _ = PeriodReviewRule.Due(kind: .week, start: now, end: now)
        _ = LevelHome.GameSummary(games: [(goals: 1, assists: nil)])
        _ = ShotPractice.Entry(key: "shot-wrist", amount: 10, at: now, confidence: 3)
        _ = TimeTrial.Record(seconds: 12, at: now)
        _ = SaveAsk.Slot(current: "", guessed: false, recent: [])
        _ = RecordReminder.Slot(weekday: 3, startMinute: 1260, endMinute: 1340)
        _ = RecordReminder.usualSlots([TimeSpan(start: now, end: now)], now: now)
        _ = InboxRule.Plan(id: "a", kind: "recordReminder", at: now, title: "t", body: "b", eventID: nil)
        XCTAssertFalse(AppHelp.sections.isEmpty)
    }
}
