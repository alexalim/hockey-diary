// 테스트 계층: Unit — 잠금 화면·워치 실시간 카드를 언제 내리는지. 끝내기를 잊은 점수판 카드가 남아 워치가 설치 창을 계속 띄웠다(12-08).
import XCTest
@testable import HockeyCore

final class LiveCardTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    // 경기·연습 한 번(두세 시간)은 카드가 그대로 남는다.
    func testFreshCardStays() {
        XCTAssertFalse(LiveCard.isStale(startedAt: t0, now: t0))
        XCTAssertFalse(LiveCard.isStale(startedAt: t0, now: t0.addingTimeInterval(3 * 3600)))
    }

    // 4시간이 지나면 낡은 카드라 내린다. 정확히 4시간째부터.
    func testCardIsStaleAfterFourHours() {
        XCTAssertFalse(LiveCard.isStale(startedAt: t0, now: t0.addingTimeInterval(4 * 3600 - 1)))
        XCTAssertTrue(LiveCard.isStale(startedAt: t0, now: t0.addingTimeInterval(4 * 3600)))
        XCTAssertTrue(LiveCard.isStale(startedAt: t0, now: t0.addingTimeInterval(30 * 3600)))
    }

    // 카드에 넘기는 낡는 시각과 내리는 기준이 같은 시각이다(둘이 어긋나면 낡았다고 보인 카드가 안 내려간다).
    func testStaleDateMatchesRule() {
        let stale = LiveCard.staleDate(startedAt: t0)
        XCTAssertEqual(stale, t0.addingTimeInterval(4 * 3600))
        XCTAssertTrue(LiveCard.isStale(startedAt: t0, now: stale))
        XCTAssertFalse(LiveCard.isStale(startedAt: t0, now: stale.addingTimeInterval(-1)))
    }

    // 기기 시계가 뒤로 가 시작 시각이 미래여도 카드를 내리지 않는다.
    func testFutureStartIsNotStale() {
        XCTAssertFalse(LiveCard.isStale(startedAt: t0, now: t0.addingTimeInterval(-600)))
    }
}
