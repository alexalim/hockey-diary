// 테스트 계층: Unit — 실력 레벨에 따라 홈이 무엇을 다르게 보여 주는지(바로 기록 순서·추천 카드·레벨 표시·주간 퀘스트 강도).
import XCTest
@testable import HockeyCore

final class LevelHomeTests: XCTestCase {
    func testQuickButtonsPutLessonsFirstForBeginnersAndGamesFirstForHighLevels() {
        XCTAssertEqual(LevelHome.quickOrder(.starter), [.record, .drill, .journal, .game])
        XCTAssertEqual(LevelHome.quickOrder(nil), LevelHome.quickOrder(.starter))
        for l in [PlayerLevel.seasoned, .expert, .elite] {
            XCTAssertEqual(LevelHome.quickOrder(l).first, .game, "\(l.title)은 경기 리뷰가 맨 앞")
            XCTAssertTrue(LevelHome.quickOrder(l).contains(.scoreboard), "\(l.title)은 점수판을 바로 연다")
        }
        for l in PlayerLevel.allCases { XCTAssertEqual(LevelHome.quickOrder(l).count, 4, "한 줄 4칸") }
    }

    func testFocusCardDiffersByLevel() {
        // 다섯 레벨 모두 다른 카드. 기술 이름은 기술 사전에 있는 것만(설명 버튼이 떠야 한다).
        let all = PlayerLevel.allCases.compactMap { LevelHome.focus($0) }
        XCTAssertEqual(all.count, 5)
        XCTAssertEqual(Set(all.map(\.title)).count, 5)
        XCTAssertNil(LevelHome.focus(nil), "레벨을 안 골랐으면 카드 없음")
        for l in PlayerLevel.allCases {
            XCTAssertTrue(LevelHome.focus(l)!.title.hasPrefix("\(l.title) 추천"), "추천이라고 보여야 한다(레벨에 맞춰 고른 것)")
        }
        let guide = Set(SkillGuide.entries.map(\.name))
        for f in all { for s in f.skills { XCTAssertTrue(guide.contains(s), "\(s)는 기술 사전에 없다") } }
        XCTAssertEqual(LevelHome.focus(.starter)?.skills.first, "하키 스톱")
        XCTAssertFalse(LevelHome.focus(.starter)!.showsGameStats)
        XCTAssertTrue(LevelHome.focus(.expert)!.showsGameStats)
        XCTAssertTrue(LevelHome.focus(.elite)!.showsGameStats)
    }

    func testBadgeShowsLevelAndCareer() {
        let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 1))!
        XCTAssertEqual(LevelHome.badge(level: .expert, startYear: 2020, now: now), "고수 · 구력 약 6년")
        XCTAssertEqual(LevelHome.badge(level: .starter, startYear: nil, now: now), "초급")
        XCTAssertEqual(LevelHome.badge(level: nil, startYear: 2020, now: now), nil, "레벨이 없으면 표시 없음")
    }

    func testGameSummaryCountsRecentGames() {
        let g = LevelHome.GameSummary(games: [(goals: 2, assists: 1), (goals: nil, assists: 1), (goals: 0, assists: 0)])
        XCTAssertEqual(g.games, 3); XCTAssertEqual(g.goals, 2); XCTAssertEqual(g.assists, 2)
        XCTAssertEqual(g.pointsPerGameText, "1.3")
        XCTAssertEqual(LevelHome.GameSummary(games: []).pointsPerGameText, "-")
    }

    func testWeeklyQuestIntensityRisesWithEveryLevel() {
        // 고급·고수·엘리트가 같은 강도라 레벨을 바꿔도 달라지는 게 없었다. 다섯 단계 모두 다르게.
        let minutes = PlayerLevel.allCases.map { Quest.target(for: .minutes, level: $0) }
        XCTAssertEqual(minutes, [60, 90, 120, 150, 180])
        for k in [QuestKind.sessions, .drills, .journals] {
            let t = PlayerLevel.allCases.map { Quest.target(for: k, level: $0) }
            XCTAssertEqual(t, t.sorted(), "\(k) 강도가 위 레벨에서 낮아진다")
        }
        XCTAssertGreaterThan(Quest.target(for: .sessions, level: .elite), Quest.target(for: .sessions, level: .seasoned))
    }
}
