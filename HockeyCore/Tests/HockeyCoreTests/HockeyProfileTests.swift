// 테스트 계층: Unit — 첫 화면 질문(언제 시작·얼마나 자주·실력)의 저장값 규칙.
import XCTest
@testable import HockeyCore

final class HockeyProfileTests: XCTestCase {
    private func date(_ y: Int, _ m: Int = 6) -> Date {
        var c = DateComponents(); c.year = y; c.month = m; c.day = 1
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    func testStartChoiceStoresAYearNotABucket() {
        // 구간('1~2년 전')을 저장하면 해가 바뀌어도 그대로라 틀려진다. 대략의 시작 해를 저장한다.
        let now = date(2026)
        XCTAssertEqual(HockeyStart.thisYear.startYear(now: now), 2026)
        XCTAssertEqual(HockeyStart.oneToTwo.startYear(now: now), 2025)
        XCTAssertEqual(HockeyStart.threeToFive.startYear(now: now), 2022)
        XCTAssertEqual(HockeyStart.overFive.startYear(now: now), 2020)
    }

    func testCareerTextAgesWithTime() {
        XCTAssertEqual(HockeyStart.careerText(startYear: 2026, now: date(2026)), "구력 1년 미만")
        XCTAssertEqual(HockeyStart.careerText(startYear: 2025, now: date(2026)), "구력 약 1년")
        // 같은 저장값이 한 해 뒤엔 한 해 늘어난다.
        XCTAssertEqual(HockeyStart.careerText(startYear: 2025, now: date(2027)), "구력 약 2년")
    }

    func testEveryChoiceReadsOnItsOwn() {
        // 버튼 글자만 봐도 '무엇을' 고르는지 보여야 한다(대상이 빠진 "1~2" 같은 버튼 금지).
        for s in HockeyStart.allCases { XCTAssertTrue(s.title.contains("시작"), s.title) }
        for f in PlayFrequency.allCases {
            XCTAssertTrue(["일주일에", "한 달에", "1년에"].contains { f.title.hasPrefix($0) }, f.title)
        }
        XCTAssertEqual(Set(PlayFrequency.allCases.map(\.title)).count, PlayFrequency.allCases.count)
        for l in PlayerLevel.allCases { XCTAssertFalse(l.abilityText.isEmpty) }
    }

    func testLevelAboveSeasonedForFormerPlayers() {
        // 고급이 끝이면 선수 출신은 고를 자리가 없다. 고급 위 칸을 두고, 퀘스트 기본 목표도 고급 이상으로.
        XCTAssertEqual(PlayerLevel.allCases.map(\.title), ["초급", "중급", "고급", "고수", "엘리트"])
        XCTAssertEqual(PlayerLevel.expert.defaultMode, .detailed)
        XCTAssertEqual(PlayerLevel.elite.defaultMode, .detailed)
        XCTAssertEqual(PlayerLevel(rawValue: "seasoned"), .seasoned, "이미 저장된 고급 값은 그대로 읽혀야 한다")
        let targets = [PlayerLevel.seasoned, .expert, .elite].map { Quest.monthlyTarget(level: $0) }
        XCTAssertEqual(targets, targets.sorted(), "위 레벨일수록 이달 기본 목표가 낮아지면 안 된다")
        XCTAssertEqual(Set(targets).count, 3)
        let w = Quest.week(containing: Date(timeIntervalSince1970: 1_790_000_000))
        let high = Quest.weekly(weekStart: w.start, level: .seasoned).map(\.target)
        for l in [PlayerLevel.expert, .elite] {
            XCTAssertEqual(Quest.weekly(weekStart: w.start, level: l).map(\.target), high, "\(l.title) 주간 퀘스트는 고급과 같은 강도")
        }
    }

    func testOnboardingShowsOnlyUntilDoneAndNeverInUITests() {
        XCTAssertTrue(Onboarding.shouldShow(done: false, arguments: []))
        XCTAssertFalse(Onboarding.shouldShow(done: true, arguments: []))
        XCTAssertFalse(Onboarding.shouldShow(done: false, arguments: ["-skipOnboarding"]), "UI 시험은 첫 누름을 뺏기지 않게 건너뛴다")
    }
}
