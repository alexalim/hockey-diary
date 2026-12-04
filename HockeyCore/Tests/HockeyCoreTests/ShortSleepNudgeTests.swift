import XCTest
import HockeyCore

// 테스트 계층: Unit — 컨디션은 사실만 말하고, 권하는 건 '뭐할까' 한 곳이다.
// 어젯밤 평소보다 1시간 넘게 덜 잤으면 '뭐할까'가 '가볍게' 카드를 낸다. 오늘 몸 상태를 직접 남겼으면 그 답이 이긴다.
final class ShortSleepNudgeTests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }()
    var now: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 15))! }

    /// 지난 n일은 평소 잠(usual분), 오늘(깬 날)은 today분.
    func days(usual: Int, baseDays: Int = 14, today: Int?) -> [ConditionDay] {
        let start = cal.startOfDay(for: now)
        var out = (1...baseDays).map { ConditionDay(day: cal.date(byAdding: .day, value: -$0, to: start)!, sleepMinutes: usual) }
        if let today { out.append(ConditionDay(day: start, sleepMinutes: today)) }
        return out
    }

    func testShortWhenLastNightWasOverAnHourBelowUsual() {
        XCTAssertTrue(ConditionTrack.sleptShort(days(usual: 420, today: 330), now: now, calendar: cal), "평소 7시간, 어젯밤 5시간 반")
        XCTAssertFalse(ConditionTrack.sleptShort(days(usual: 420, today: 370), now: now, calendar: cal), "50분 덜 잔 건 평소 범위")
    }

    func testSilentWithoutEnoughHistoryOrLastNight() {
        XCTAssertFalse(ConditionTrack.sleptShort(days(usual: 420, baseDays: 6, today: 200), now: now, calendar: cal), "평소 자료가 7일 미만이면 말하지 않는다")
        XCTAssertFalse(ConditionTrack.sleptShort(days(usual: 420, today: nil), now: now, calendar: cal), "어젯밤 기록이 없으면 빈칸이지 나쁜 날이 아니다")
    }

    func testWhatNowGoesLightAfterShortSleep() {
        var f = WhatNow.Facts(now: now, drills: [WhatNow.DrillFact(skillName: "스케이팅", at: now)])
        f.shortSleepToday = true
        let drill = WhatNow.suggest(f, calendar: cal).first { $0.kind == .drill }
        XCTAssertEqual(drill?.title.hasPrefix("오늘은 가볍게"), true)
        XCTAssertEqual(drill?.detail.contains("평소보다 1시간 넘게 덜 잤어요"), true, "왜 가볍게인지 사실을 말한다")
    }

    func testOwnBodyAnswerBeatsSleepData() {
        // 잠은 짧았지만 본인이 '좋음'이라고 남겼다 → 체감이 이긴다.
        var f = WhatNow.Facts(now: now, bodyCheckedToday: true, drills: [WhatNow.DrillFact(skillName: "스케이팅", at: now)])
        f.shortSleepToday = true
        f.bodyToday = 4
        let drill = WhatNow.suggest(f, calendar: cal).first { $0.kind == .drill }
        XCTAssertEqual(drill?.title.hasPrefix("오늘은 가볍게"), false)
    }

    func testLowBodyKeepsItsOwnReason() {
        var f = WhatNow.Facts(now: now, bodyCheckedToday: true, drills: [WhatNow.DrillFact(skillName: "스케이팅", at: now)])
        f.bodyToday = 1
        let drill = WhatNow.suggest(f, calendar: cal).first { $0.kind == .drill }
        XCTAssertEqual(drill?.detail.hasPrefix("몸이 무거운 날이에요"), true)
    }
}
