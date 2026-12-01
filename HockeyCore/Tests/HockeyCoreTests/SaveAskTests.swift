// 테스트 계층: Unit — 저장 전에 묻는 질문(자주 쓴 장소·스케이트·상대 팀·배운 기술)을 언제·무엇으로 묻는지.
import XCTest
@testable import HockeyCore

final class SaveAskTests: XCTestCase {
    func testUsualCountsTwiceOrMoreAndBreaksTiesByRecency() {
        // 최신이 앞. 'B'와 'A'가 2번씩이면 더 최근에 쓴 B가 먼저. 1번 쓴 C는 '자주'가 아니다.
        let v = SaveAsk.usual(["B", "A", " ", "C", "B", "A", "A"])
        XCTAssertEqual(v, ["A", "B"])   // A 3번, B 2번
        XCTAssertEqual(SaveAsk.usual(["B", "A", "A", "B"]), ["B", "A"])
        XCTAssertEqual(SaveAsk.usual(["C"]), [])
        // 앞뒤 공백은 같은 값으로 센다. 빈 값은 세지 않는다.
        XCTAssertEqual(SaveAsk.usual(["목동 ", "목동", ""]), ["목동"])
        // 최근 window 개만 본다(옛날에 다니던 곳이 계속 뜨지 않게).
        XCTAssertEqual(SaveAsk.usual(["N", "N"] + Array(repeating: "O", count: 30), window: 3), ["N"])
        XCTAssertEqual(SaveAsk.usual(Array("ABCDEFG".map(String.init)) + Array("ABCDEFG".map(String.init))).count, 3)
    }

    func testAsksEmptyFieldsInOrderOnlyWhenThereIsSomethingToOffer() {
        let q = SaveAsk.questions(
            rink: .init(current: "", recent: ["목동", "목동", "태릉"]),
            skate: .init(current: "s1", guessed: true, recent: ["s2", "s2", "s1"]),
            opponent: .init(current: "", recent: ["블루"]),          // 1번뿐이라 안 묻는다
            lessonSkill: .init(current: "", recent: ["크로스오버", "크로스오버"]))
        XCTAssertEqual(q.map(\.field), [.rink, .skate, .lessonSkill])
        XCTAssertEqual(q.first?.options, ["목동"])
        // 짐작으로 채운 값은 '자주'가 아니어도 고를 수 있게 맨 앞에 둔다.
        XCTAssertEqual(q[1].options, ["s1", "s2"])
    }

    func testDoesNotAskWhatTheUserAlreadyChoseOrWhatDoesNotApply() {
        // 직접 고르거나 템플릿·일정으로 채운 값(guessed=false)은 묻지 않는다. 해당 없는 칸(nil)도.
        let q = SaveAsk.questions(
            rink: .init(current: "목동", guessed: false, recent: ["태릉", "태릉"]),
            skate: nil, opponent: .init(current: "레드", recent: ["블루", "블루"]), lessonSkill: nil)
        XCTAssertTrue(q.isEmpty)
    }

    func testGuessedValueIsConfirmedEvenWithOnlyOnePastRecord() {
        // 지난 기록에서 몰래 채운 장소는, 기록이 하나뿐이어도 맞는지 묻는다(빠른 기록에선 접혀 안 보인다).
        let q = SaveAsk.questions(rink: .init(current: "목동", guessed: true, recent: ["목동"]),
                                  skate: nil, opponent: nil, lessonSkill: nil)
        XCTAssertEqual(q.map(\.field), [.rink])
        XCTAssertEqual(q.first?.options, ["목동"])
    }
}
