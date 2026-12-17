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

    // 이미 들어간 중복을 알려 줄 때(빌드 159 제보 "아직 중복 자료"). 잘못 알리면 멀쩡한 기록을 지우게 되니 저장할 때보다 엄격하다.
    func testFindsPairWithAlmostTheSameTime() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let pair = try XCTUnwrap(TimeMerge.duplicatePair([(a, span(-300, -200)), (b, span(0, 109)), (c, span(3, 110))], kept: []))
        XCTAssertEqual([pair.first, pair.second], [b, c])
    }

    func testShortGameInsideLongLessonIsNotADuplicate() {
        XCTAssertNil(TimeMerge.duplicatePair([(UUID(), span(0, 244)), (UUID(), span(60, 150))], kept: []), "긴 수업 안의 짧은 경기")
        XCTAssertNil(TimeMerge.duplicatePair([(UUID(), span(0, 0)), (UUID(), span(0, 0))], kept: []), "길이가 없는 기록은 견줄 수 없다")
        XCTAssertNil(TimeMerge.duplicatePair([], kept: []))
    }

    func testKeptPairIsNotAskedAgainInAnyOrder() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let pair = try XCTUnwrap(TimeMerge.duplicatePair([(a, span(0, 60)), (b, span(0, 60))], kept: []))
        XCTAssertNil(TimeMerge.duplicatePair([(b, span(0, 60)), (a, span(0, 60))], kept: [pair.id]), "둘 다 두겠다고 했으면 다시 묻지 않는다")
        XCTAssertNotNil(TimeMerge.duplicatePair([(a, span(0, 60)), (b, span(0, 60)), (c, span(0, 60))], kept: [pair.id]), "새로 생긴 짝은 묻는다")
    }
}
