// 테스트 계층: Unit — 끼워 넣는 이름 뒤 조사(받침에 따라 은/는·과/와·으로/로)와, 영문·입력 중 검색.
import XCTest
@testable import HockeyCore

final class KoreanTextTests: XCTestCase {
    func testParticleFollowsFinalConsonant() {
        XCTAssertEqual(Josa.eun("초급"), "초급은")
        XCTAssertEqual(Josa.eun("고수"), "고수는")
        XCTAssertEqual(Josa.eun("엘리트"), "엘리트는")
        XCTAssertEqual(Josa.gwa("7일"), "7일과")
        XCTAssertEqual(Josa.gwa("전체"), "전체와")
        XCTAssertEqual(Josa.ro("경기"), "경기로")
        XCTAssertEqual(Josa.ro("수업"), "수업으로")
        XCTAssertEqual(Josa.ro("목동"), "목동으로")
        XCTAssertEqual(Josa.ro("저녁반"), "저녁반으로")
        XCTAssertEqual(Josa.eul("하키 스톱"), "하키 스톱을")
    }

    func testQuestReasonUsesRightParticleForEveryLevel() {
        // '고수은'·'엘리트은'이 나왔다(새 레벨 이름이 받침 없이 끝난다).
        XCTAssertTrue(Quest.targetReason(level: .expert, frequency: nil).hasPrefix("고수는 "))
        XCTAssertTrue(Quest.targetReason(level: .elite, frequency: nil).hasPrefix("엘리트는 "))
        XCTAssertTrue(Quest.targetReason(level: .seasoned, frequency: nil).hasPrefix("고급은 "))
    }

    func testTrendComparisonParticle() {
        let t = Trend(buckets: [], total: 3, previousTotal: 3)
        XCTAssertEqual(t.comparison(.sessions, periodTitle: "전체"), "그 전 전체와 같아요.")
        XCTAssertEqual(t.comparison(.sessions, periodTitle: "30일"), "그 전 30일과 같아요.")
    }

    func testEnglishSkillNamesFindKoreanSkills() {
        // 영어 용어로 찾으면 아무것도 안 나오고 '새 기술로 추가'만 떠서 같은 기술이 두 번 생겼다.
        XCTAssertTrue(SkillSearch.matches("crossover", name: "크로스오버"))
        XCTAssertTrue(SkillSearch.matches("Hockey Stop", name: "하키 스톱"))
        XCTAssertTrue(SkillSearch.matches("slap", names: ["슬랩 샷"]))
        XCTAssertTrue(SkillSearch.matches("wrist shot", names: ["리스트 샷"]))
        XCTAssertTrue(SkillSearch.matches("backward", names: ["서클 뒤로 타기", "백워드 스케이팅"]), "드릴은 기술 이름으로도 찾는다")
        XCTAssertNotNil(SkillSearch.rank("faceoff", name: "페이스오프"))
        XCTAssertNil(SkillSearch.rank("crossover", name: "하키 스톱"))
        XCTAssertTrue(SkillSearch.isSame("crossover", "크로스오버"), "영어 이름을 쳐도 새 기술 추가를 띄우지 않는다")
        // 영어 이름은 사전 기술에만. 모르는 영어는 그대로 못 찾는다.
        XCTAssertFalse(SkillSearch.matches("zamboni", name: "크로스오버"))
    }

    func testHalfTypedSyllableKeepsResults() {
        // '크로스오'를 치는 도중엔 '크로스ㅇ'이 된다. 그때 결과가 사라지고 '크로스ㅇ' 새 기술 추가가 떴다.
        XCTAssertTrue(SkillSearch.matches("크로스ㅇ", name: "크로스오버"))
        XCTAssertEqual(SkillSearch.rank("크로스ㅇ", name: "크로스오버"), 1)
        XCTAssertTrue(SkillSearch.matches("하키 ㅅ", name: "하키 스톱"))
        XCTAssertFalse(SkillSearch.matches("크로스ㄱ", name: "크로스오버"))
        XCTAssertTrue(SkillSearch.isStillTyping("크로스ㅇ"))
        XCTAssertTrue(SkillSearch.isStillTyping("ㅋㄹ"))
        XCTAssertFalse(SkillSearch.isStillTyping("크로스오버"))
        XCTAssertFalse(SkillSearch.isStillTyping("edge"))
    }
}
