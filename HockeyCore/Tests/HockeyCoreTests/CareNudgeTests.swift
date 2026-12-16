import XCTest
import HockeyCore

// 테스트 계층: Unit — 챙겨 주는 한마디. 타기 전 알림은 하루 한 번, 자는 시간엔 울리지 않는다.
final class CareNudgeTests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }()
    func d(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }
    // 2026-12-16은 수요일(weekday 4).
    let wednesday = RecordReminder.Slot(weekday: 4, startMinute: 21 * 60, endMinute: 22 * 60 + 20)

    func fires(_ slots: [RecordReminder.Slot] = [], events: [Date] = [], recorded: [Date] = [], now: Date) -> [CareNudge.Fire] {
        CareNudge.beforeIce(slots: slots, eventStarts: events, recordedDays: recorded, now: now, calendar: cal)
    }

    func testTwoHoursBeforeUsualSlotAndEvent() {
        XCTAssertEqual(fires([wednesday], now: d(16, 10)), [.init(at: d(16, 19), planned: false)])
        XCTAssertEqual(fires(events: [d(18, 20)], now: d(16, 10)), [.init(at: d(18, 18), planned: true)])
    }

    func testOncePerDayAndEventWinsOverUsualSlot() {
        // 같은 날 평소 시간과 팀 일정 둘이 있어도 첫 일정 기준으로 한 번만.
        XCTAssertEqual(fires([wednesday], events: [d(16, 20), d(16, 15)], now: d(16, 10)), [.init(at: d(16, 13), planned: true)])
    }

    func testSilentWhenPastRecordedOrTooEarly() {
        XCTAssertTrue(fires([wednesday], now: d(16, 19, 30)).isEmpty, "이미 지난 시각")
        XCTAssertTrue(fires([wednesday], recorded: [d(16, 7)], now: d(16, 10)).isEmpty, "그날 이미 탔으면 평소 시간 알림은 안 보낸다")
        XCTAssertTrue(fires(events: [d(17, 6)], now: d(16, 10)).isEmpty, "새벽 수업 2시간 전은 자는 시간")
        XCTAssertEqual(fires(events: [d(17, 10)], now: d(16, 10)).count, 1, "아침 8시부터는 보낸다")
    }

    func testOnlyNextSevenDays() {
        XCTAssertTrue(fires(events: [d(25, 20)], now: d(16, 10)).isEmpty)
    }

    func testWaterOnlyRightAfterSession() {
        XCTAssertNotNil(CareNudge.afterIce(start: d(16, 20), end: d(16, 21), now: d(16, 21, 30)))
        XCTAssertNil(CareNudge.afterIce(start: d(15, 20), end: d(15, 21), now: d(16, 10)), "지난 기록을 나중에 적을 땐 말하지 않는다")
        XCTAssertNil(CareNudge.afterIce(start: d(17, 20), end: d(17, 21), now: d(16, 10)), "아직 안 탄 기록")
    }
}
