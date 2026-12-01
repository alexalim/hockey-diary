// 테스트 계층: Unit — 시간 재기 과제의 최고·최근·처음 대비 변화(짧을수록 좋다).
import XCTest
@testable import HockeyCore

final class TimeTrialTests: XCTestCase {
    private func t(_ day: Double) -> Date { Date(timeIntervalSince1970: 1_790_000_000 + day * 86_400) }

    func testSummaryBestLatestFirstAndIgnoresBadValues() {
        let r: [TimeTrial.Record] = [.init(seconds: 14.0, at: t(0)), .init(seconds: 12.5, at: t(7)),
                                     .init(seconds: 13.1, at: t(14)), .init(seconds: 0, at: t(15)), .init(seconds: 999, at: t(16))]
        let s = TimeTrial.summary(r)!
        XCTAssertEqual(s.best, 12.5); XCTAssertEqual(s.latest, 13.1); XCTAssertEqual(s.first, 14.0)
        XCTAssertEqual(s.count, 3, "0초·10분 넘는 값은 뺀다")
        XCTAssertEqual(s.recent, [14.0, 12.5, 13.1])
        XCTAssertEqual(TimeTrial.changeText(s), "처음보다 0.9초 빨라졌어요.")
        XCTAssertNil(TimeTrial.summary([]))
    }

    func testChangeTextOneRecordAndSlower() {
        let one = TimeTrial.summary([.init(seconds: 10, at: t(0))])!
        XCTAssertEqual(TimeTrial.changeText(one), "한 번 쟀어요. 몇 주 뒤에 다시 재 보세요.")
        let slower = TimeTrial.summary([.init(seconds: 10, at: t(0)), .init(seconds: 10.6, at: t(3))])!
        XCTAssertEqual(TimeTrial.changeText(slower), "처음보다 0.6초 느려요. 컨디션 탓일 수도 있어요.")
    }

    func testNewBest() {
        let prev: [TimeTrial.Record] = [.init(seconds: 12, at: t(0))]
        XCTAssertTrue(TimeTrial.isNewBest(11.8, previous: prev))
        XCTAssertFalse(TimeTrial.isNewBest(12.0, previous: prev))
        XCTAssertFalse(TimeTrial.isNewBest(9, previous: []), "첫 기록은 최고로 치지 않는다")
        XCTAssertEqual(TimeTrial.secondsText(12.34), "12.3초")
        for c in TimeTrial.allCases { XCTAssertFalse(c.how.isEmpty) }
    }
}
