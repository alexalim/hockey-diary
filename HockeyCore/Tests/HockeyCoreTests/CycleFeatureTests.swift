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

    func testHidingThenShowingAgainRestoresWhatWasOn() {
        // 빌드 141 제보: 설정에서 껐다 다시 켰더니 생리 기간이 안 보였다(끌 때 '같이 보기' 동의까지 지웠다).
        // 숨기기는 보이는 것만 바꾸고 동의는 그대로 둔다. 다시 켜면 전처럼 보인다.
        let off = CycleFeature.toggled(on: false, consent: true)
        XCTAssertEqual(off.raw, "off")
        XCTAssertTrue(off.consent, "숨겨도 동의는 남는다")
        XCTAssertFalse(CycleFeature.showsCycle(raw: off.raw, consent: off.consent), "숨긴 동안엔 안 보인다")
        let on = CycleFeature.toggled(on: true, consent: off.consent)
        XCTAssertTrue(CycleFeature.showsCycle(raw: on.raw, consent: on.consent), "다시 켜면 전처럼 보인다")
        XCTAssertFalse(CycleFeature.showsCycle(raw: "on", consent: false), "동의한 적 없으면 칸을 보여도 기록은 안 읽는다")
    }

    func testStoredValuesStayStable() {
        // UserDefaults 에 그대로 남는 값이라 바꾸면 이미 고른 답이 사라진다.
        XCTAssertEqual(CycleFeature.key, "cycle.feature")
        XCTAssertEqual(CycleFeature.shown.rawValue, "on")
        XCTAssertEqual(CycleFeature.hidden.rawValue, "off")
    }
}
