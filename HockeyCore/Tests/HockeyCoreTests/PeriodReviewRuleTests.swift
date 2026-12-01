// 테스트 계층: Unit — 주간·월간 돌아보기를 언제 묻는지(끝난 기간·기록 있음·아직 안 돌아봄, 밀린 것은 쌓지 않음).
import XCTest
@testable import HockeyCore

final class PeriodReviewRuleTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2   // 월요일 시작
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }()
    private func d(_ m: Int, _ day: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: h))!
    }

    func testWeeklyDueWhenLastWeekHadRecords() {
        // 2026-11-18(수) 기록, 지금 11-24(화) → 지난주(11/16~22) 돌아보기
        let due = PeriodReviewRule.due(now: d(11, 24), sessionDates: [d(11, 18)], reviewed: [], calendar: cal)
        XCTAssertEqual(due?.kind, .week)
        XCTAssertTrue(cal.isDate(due!.start, inSameDayAs: d(11, 16)))
        XCTAssertEqual(PeriodReviewRule.title(due!, calendar: cal), "지난주(11월 16일~22일)")
    }

    func testNotDueWithoutRecordsOrWhenReviewed() {
        XCTAssertNil(PeriodReviewRule.due(now: d(11, 24), sessionDates: [d(11, 24)], reviewed: [], calendar: cal),
                     "이번 주 기록만 있으면 아직 끝난 기간이 아니다")
        XCTAssertNil(PeriodReviewRule.due(now: d(11, 24), sessionDates: [d(11, 18)], reviewed: [(.week, d(11, 16, 0))], calendar: cal))
        XCTAssertNil(PeriodReviewRule.due(now: d(11, 24), sessionDates: [d(11, 2)], reviewed: [], calendar: cal),
                     "더 지난 주는 쌓아서 묻지 않는다")
    }

    func testMonthlyFirstInFirstWeekOfMonth() {
        // 12/2(수): 11월에 기록 → 월간 먼저
        let due = PeriodReviewRule.due(now: d(12, 2), sessionDates: [d(11, 26)], reviewed: [], calendar: cal)
        XCTAssertEqual(due?.kind, .month)
        XCTAssertEqual(PeriodReviewRule.title(due!, calendar: cal), "11월")
        // 월간을 돌아봤으면 주간(11/23~29)
        let next = PeriodReviewRule.due(now: d(12, 2), sessionDates: [d(11, 26)], reviewed: [(.month, d(11, 1, 0))], calendar: cal)
        XCTAssertEqual(next?.kind, .week)
        XCTAssertEqual(PeriodReviewRule.title(next!, calendar: cal), "지난주(11월 23일~29일)")
        // 12/10: 첫 주가 지나 월간은 더 묻지 않는다
        XCTAssertNotEqual(PeriodReviewRule.due(now: d(12, 10), sessionDates: [d(11, 26), d(12, 3)], reviewed: [], calendar: cal)?.kind, .month)
    }

    func testWeekTitleAcrossMonths() {
        let due = PeriodReviewRule.Due(kind: .week, start: d(11, 30, 0), end: d(12, 7, 0))
        XCTAssertEqual(PeriodReviewRule.title(due, calendar: cal), "지난주(11월 30일~12월 6일)")
    }
}
