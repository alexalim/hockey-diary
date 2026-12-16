import XCTest
import HockeyCore

// 테스트 계층: Unit — 며칠 안 탄 날 '뭐할까'가 권하는 지상 운동과, 타러 가기 직전 먹을 것 한마디.
final class GroundDrillTests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }()
    func d(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }

    func testGroundDrillsStayOutOfSkillCatalog() {
        XCTAssertFalse(DrillCatalog.ground.isEmpty)
        for g in DrillCatalog.ground {
            XCTAssertTrue(g.offIce, g.title)
            XCTAssertFalse(g.howTo.isEmpty, g.title)
            XCTAssertNotNil(DrillCatalog.drill(g.key), "키로 찾아 바로 시작할 수 있어야")
            XCTAssertFalse(SkillGuide.entries.contains { $0.name == g.skillName }, "달리기를 하키 기술 연습으로 세지 않는다")
        }
        let keys = (DrillCatalog.all + DrillCatalog.classBlocks + DrillCatalog.ground).map(\.key)
        XCTAssertEqual(Set(keys).count, keys.count, "키 중복 없음")
    }

    func testSuggestsGroundAfterThreeDaysOff() {
        func card(_ now: Date, last: Date, events: [HomePrompt.Event] = []) -> WhatNow.Suggestion? {
            WhatNow.suggest(WhatNow.Facts(now: now, events: events, lastSessionAt: last), calendar: cal).first { $0.kind == .drill }
        }
        XCTAssertEqual(card(d(16, 14), last: d(13, 20))?.title.hasPrefix("오늘은 지상 운동"), true)
        XCTAssertEqual(card(d(16, 14), last: d(14, 20))?.title.hasPrefix("오늘은 지상 운동"), false, "이틀은 아직")
        let tonight = HomePrompt.Event(title: "정규게임", start: d(16, 20), minutes: 90, logged: false)
        XCTAssertEqual(card(d(16, 14), last: d(10, 20), events: [tonight])?.title.hasPrefix("오늘은 지상 운동"), false, "오늘 타러 가는 날")
    }

    func testGroundFitsFreeTime() {
        for day in 16...20 {
            var f = WhatNow.Facts(now: d(day, 14), lastSessionAt: d(10, 20))
            f.minutesFree = 5
            let key = WhatNow.suggest(f, calendar: cal).first { $0.kind == .drill }?.key ?? ""
            let drill = DrillCatalog.drill(key)
            XCTAssertNotNil(drill)
            XCTAssertLessThanOrEqual(StarterRoutine.estimatedMinutes([RoutineItem(drillKey: key, target: drill?.defaultTarget ?? 99)]), 5, "5분이면 5분 안에 끝나는 것")
        }
    }

    func testGroundRotatesByDayAndStaysHomeAtNight() {
        let byDay = (16...20).map { WhatNow.pickGround([], now: d($0, 14), calendar: cal).key }
        XCTAssertEqual(Set(byDay).count, DrillCatalog.careDrills.count, "날마다 다른 운동")
        XCTAssertEqual(WhatNow.pickGround([], now: d(16, 14), calendar: cal), WhatNow.pickGround([], now: d(16, 18), calendar: cal), "같은 날은 같은 답")
        for day in 16...22 {
            XCTAssertFalse(WhatNow.pickGround([], now: d(day, 22), calendar: cal).outdoor, "밤엔 나가라고 하지 않는다")
        }
    }

    func testGroundPrefersLeastDone() {
        let done = DrillCatalog.careDrills.filter { $0.key != "ground-lunge" }.map { WhatNow.DrillFact(skillName: $0.skillName, at: d(15, 10)) }
        XCTAssertEqual(WhatNow.pickGround(done, now: d(16, 14), calendar: cal).key, "ground-lunge")
    }

    func testEatReminderOnlyCloseToEvent() {
        let ev = HomePrompt.Event(title: "정규게임", start: d(16, 20), minutes: 90, logged: false)
        func detail(_ now: Date) -> String? { WhatNow.suggest(WhatNow.Facts(now: now, events: [ev]), calendar: cal).first { $0.kind == .prepareEvent }?.detail }
        XCTAssertEqual(detail(d(16, 18))?.contains("먹고"), true)
        XCTAssertEqual(detail(d(16, 9))?.contains("먹고"), false)
    }
}
