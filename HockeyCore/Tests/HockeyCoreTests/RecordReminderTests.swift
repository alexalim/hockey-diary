// 테스트 계층: Unit — 기록 알림 판단: 평소 타는 요일·시간, 알림 시각, '기타' 운동을 하키로 볼지.
import XCTest
@testable import HockeyCore

final class RecordReminderTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }()
    private func d(_ m: Int, _ day: Int, _ h: Int, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: h, minute: min))!
    }
    private func span(_ m: Int, _ day: Int, _ h: Int, _ mins: Int = 80) -> TimeSpan {
        TimeSpan(start: d(m, day, h), end: d(m, day, h).addingTimeInterval(Double(mins) * 60))
    }

    /// 11월 화요일(3·10·17·24일) 밤 9시 80분 — 4주 연속. 목요일은 한 번뿐.
    private var tuesdays: [TimeSpan] { [span(11, 3, 21), span(11, 10, 21), span(11, 17, 21), span(11, 24, 21), span(11, 19, 20)] }

    func testUsualSlotNeedsThreeWeeks() {
        let slots = RecordReminder.usualSlots(tuesdays, now: d(11, 30, 12), calendar: cal)
        XCTAssertEqual(slots, [RecordReminder.Slot(weekday: 3, startMinute: 21 * 60, endMinute: 22 * 60 + 20)],
                       "화요일만(목요일 1번은 '평소'가 아니다)")
    }

    func testUsualFireIsAnHourAfterUsualEndAndSkipsRecordedDays() {
        let slots = RecordReminder.usualSlots(tuesdays, now: d(11, 30, 12), calendar: cal)
        // 11/30(월) 정오 기준 7일: 12/1(화) 23:20
        let fires = RecordReminder.usualFires(slots: slots, recordedDays: [], now: d(11, 30, 12), calendar: cal)
        XCTAssertEqual(fires, [d(12, 1, 23, 20)])
        XCTAssertEqual(RecordReminder.usualFires(slots: slots, recordedDays: [d(12, 1, 21)], now: d(11, 30, 12), calendar: cal), [],
                       "그날 이미 기록했으면 안 울린다")
        // 늦게 끝나는 자리는 밤 11시 30분으로 당긴다
        let late = [RecordReminder.Slot(weekday: 3, startMinute: 22 * 60, endMinute: 23 * 60 + 10)]
        XCTAssertEqual(RecordReminder.usualFires(slots: late, recordedDays: [], now: d(11, 30, 12), calendar: cal), [d(12, 1, 23, 30)])
    }

    func testEventFiresThirtyMinutesAfterEndUnlessLinked() {
        let now = d(12, 1, 12)
        let f = RecordReminder.eventFires([(id: "a", end: d(12, 2, 22), linked: false),
                                           (id: "b", end: d(12, 3, 22), linked: true),
                                           (id: "c", end: d(11, 30, 22), linked: false),
                                           (id: "e", end: d(12, 30, 22), linked: false)], now: now)
        XCTAssertEqual(f, [RecordReminder.EventFire(id: "a", at: d(12, 2, 22, 30))], "이어진 일정·지난 일정·2주 넘게 남은 일정은 뺀다")
        XCTAssertEqual(RecordReminder.dropUsualOnEventDays([d(12, 2, 23, 20), d(12, 9, 23, 20)], events: f, calendar: cal), [d(12, 9, 23, 20)])
    }

    func testOtherWorkoutMatchesUsualSlot() {
        let slots = [RecordReminder.Slot(weekday: 3, startMinute: 21 * 60, endMinute: 22 * 60 + 20)]
        XCTAssertTrue(RecordReminder.matchesUsual(span(12, 1, 20, 60), slots: slots, calendar: cal), "화요일 저녁 8시 시작 — 평소 9시 ±90분")
        XCTAssertFalse(RecordReminder.matchesUsual(span(12, 1, 7, 60), slots: slots, calendar: cal), "화요일 아침 달리기는 아니다")
        XCTAssertFalse(RecordReminder.matchesUsual(span(12, 2, 21, 60), slots: slots, calendar: cal), "다른 요일은 아니다")
    }
}
