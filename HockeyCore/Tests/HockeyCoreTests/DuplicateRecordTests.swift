import XCTest
import HockeyCore

// 테스트 계층: Unit — 새로 저장하려는 시간이 이미 있는 기록과 같은 활동인지(빌드 157 제보: 같은 수업 1시간 49분이 두 건).
final class DuplicateRecordTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func span(_ from: Double, _ to: Double) -> TimeSpan { TimeSpan(start: t0.addingTimeInterval(from * 60), end: t0.addingTimeInterval(to * 60)) }

    func testSameWorkoutTwiceIsFound() {
        XCTAssertTrue(TimeMerge.isLogged(span(0, 109), in: [span(0, 109)]))
        XCTAssertTrue(TimeMerge.isLogged(span(5, 100), in: [span(-300, -200), span(0, 109)]), "다른 기기가 조금 다르게 재도")
    }

    func testBackToBackActivitiesAreNotDuplicates() {
        XCTAssertFalse(TimeMerge.isLogged(span(110, 170), in: [span(0, 109)]), "수업 바로 뒤 경기")
        XCTAssertFalse(TimeMerge.isLogged(span(90, 190), in: [span(0, 109)]), "끝과 시작이 조금 겹친 것")
        XCTAssertFalse(TimeMerge.isLogged(span(0, 109), in: []))
    }
}
