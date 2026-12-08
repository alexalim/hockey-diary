// 테스트 계층: Unit — 별점 부탁 창을 언제 띄울지(저장 횟수·같은 버전·90일) 규칙만 본다. 실제 창은 iOS가 띄운다.
import XCTest
@testable import HockeyCore

final class AppRatingTests: XCTestCase {
    private let day: TimeInterval = 24 * 60 * 60
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func saved(_ n: Int, from state: AppRating.State = .init()) -> AppRating.State {
        (0..<n).reduce(state) { s, _ in AppRating.recordingSavedSession(s) }
    }

    func testWaitsUntilThirdSave() {
        XCTAssertFalse(AppRating.shouldAsk(saved(2), version: "1.0.0", now: now))
        XCTAssertTrue(AppRating.shouldAsk(saved(3), version: "1.0.0", now: now))
    }

    func testNeverTwiceInSameVersion() {
        let after = AppRating.asked(saved(3), version: "1.0.0", now: now)
        XCTAssertEqual(after.savedSessions, 0)
        XCTAssertFalse(AppRating.shouldAsk(saved(10, from: after), version: "1.0.0", now: now.addingTimeInterval(400 * day)))
    }

    func testNewVersionWaitsNinetyDays() {
        let after = AppRating.asked(saved(3), version: "1.0.0", now: now)
        let again = saved(3, from: after)
        XCTAssertFalse(AppRating.shouldAsk(again, version: "1.1.0", now: now.addingTimeInterval(89 * day)))
        XCTAssertTrue(AppRating.shouldAsk(again, version: "1.1.0", now: now.addingTimeInterval(91 * day)))
    }

    func testStateSurvivesJSON() throws {
        let state = AppRating.asked(saved(3), version: "1.0.0", now: now)
        let back = try JSONDecoder().decode(AppRating.State.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(back, state)
    }
}
