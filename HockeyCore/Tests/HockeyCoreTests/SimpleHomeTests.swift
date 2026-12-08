// 테스트 계층: Unit — 홈을 간단히 보는지. 홈 설정을 따로 두지 않고 기록 방식(간단·보통·자세히) 하나로 정한다(12-08).
import XCTest
@testable import HockeyCore

final class SimpleHomeTests: XCTestCase {
    // 직접 '간단'을 고르면 레벨과 상관없이 간단 홈.
    func testSimpleModeIsSimpleHome() {
        XCTAssertTrue(RecordMode.isSimpleHome(.simple, level: nil))
        XCTAssertTrue(RecordMode.isSimpleHome(.simple, level: .elite))
    }

    // 레벨에 맞춤이면 초급만 간단 홈(초급의 기본 입력이 간단이다).
    func testAutoFollowsLevel() {
        XCTAssertTrue(RecordMode.isSimpleHome(.auto, level: .starter))
        XCTAssertFalse(RecordMode.isSimpleHome(.auto, level: .growing))
        XCTAssertFalse(RecordMode.isSimpleHome(.auto, level: .seasoned))
    }

    // 레벨을 안 정했으면 보통이라 홈은 지금처럼 다 보인다(처음 온 사람이 실력 질문 카드를 봐야 한다).
    func testAutoWithoutLevelShowsEverything() {
        XCTAssertFalse(RecordMode.isSimpleHome(.auto, level: nil))
    }

    // 보통·자세히는 지금처럼 다 보인다.
    func testNormalAndDetailedShowEverything() {
        XCTAssertFalse(RecordMode.isSimpleHome(.normal, level: .starter))
        XCTAssertFalse(RecordMode.isSimpleHome(.detailed, level: .starter))
    }
}
