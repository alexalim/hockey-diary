import XCTest
import HockeyCore

// 테스트 계층: Unit — 생리 주기 칸을 보일지(처음 설치 때 묻고 설정에서 바꾼다). 성별은 묻지 않는다.
final class CycleFeatureTests: XCTestCase {
    func testOnlyHiddenChoiceHidesCycleRows() {
        XCTAssertTrue(CycleFeature(raw: "on").isVisible, "보이기를 고르면 보인다")
        XCTAssertFalse(CycleFeature(raw: "off").isVisible, "숨기기를 고르면 생리 주기 칸이 모두 사라진다")
    }

    func testExistingUsersWhoWereNeverAskedKeepSeeingIt() {
        // 이 질문이 생기기 전에 설치한 사람은 답이 없다. 갑자기 칸이 사라지면 안 된다(켜 둔 사람도 있다).
        XCTAssertEqual(CycleFeature(raw: ""), .unasked)
        XCTAssertTrue(CycleFeature(raw: "").isVisible)
        XCTAssertEqual(CycleFeature(raw: "이상한 값"), .unasked, "모르는 값은 묻기 전과 같게")
    }

    func testStoredValuesStayStable() {
        // UserDefaults 에 그대로 남는 값이라 바꾸면 이미 고른 답이 사라진다.
        XCTAssertEqual(CycleFeature.key, "cycle.feature")
        XCTAssertEqual(CycleFeature.shown.rawValue, "on")
        XCTAssertEqual(CycleFeature.hidden.rawValue, "off")
    }
}
