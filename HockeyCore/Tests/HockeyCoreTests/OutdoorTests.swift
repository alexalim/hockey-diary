import XCTest
import HockeyCore

// 테스트 계층: Unit — 시간별 날씨로 나가라·집에서 하라를 정하고, '뭐 할까' 추천에 반영한다.
final class OutdoorTests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }()
    func d(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }

    func reading(temp: Double = 10, sky: Outdoor.Sky = .clear, wet: Outdoor.Wet = .none, wind: Double = 2, next: Outdoor.Wet = .none) throws -> Outdoor.Reading {
        try XCTUnwrap(Outdoor.reading([.init(at: d(16, 14), temp: temp, sky: sky, wet: wet, wind: wind),
                                       .init(at: d(16, 15), temp: temp, sky: sky, wet: next, wind: wind)], now: d(16, 14, 30)))
    }

    func testReadsTheCurrentHour() throws {
        XCTAssertEqual(try reading(temp: 5.6).text, "6° 맑음")
        XCTAssertEqual(try reading(sky: .cloudy).text, "10° 흐림")
        XCTAssertEqual(try reading(sky: .cloudy, wet: .snow).text, "10° 눈")
    }

    func testOldForecastIsNotUsed() {
        let hours = [Outdoor.Hour(at: d(16, 14), temp: 10, sky: .clear)]
        XCTAssertNotNil(Outdoor.reading(hours, now: d(16, 14, 59)))
        XCTAssertNil(Outdoor.reading(hours, now: d(16, 15)), "예보가 끝난 시각")
        XCTAssertNil(Outdoor.reading([], now: d(16, 14)))
    }

    func testOutlook() throws {
        XCTAssertEqual(try reading().outlook, .goOut("날이 맑아요."))
        XCTAssertEqual(try reading(sky: .cloudy).outlook, .goOut("비 소식이 없어요."))
        XCTAssertEqual(try reading(wet: .rain).outlook, .stayIn("밖에 비가 와요."))
        XCTAssertEqual(try reading(next: .rain).outlook, .stayIn("곧 비나 눈이 올 것 같아요."))
        XCTAssertEqual(try reading(temp: -8).outlook, .stayIn("밖이 많이 추워요."))
        XCTAssertEqual(try reading(temp: 33).outlook, .stayIn("밖이 많이 더워요."))
        XCTAssertEqual(try reading(wind: 12).outlook, .stayIn("바람이 세게 불어요."))
    }

    func testEveryRegionPointsInsideKorea() {
        for r in Outdoor.Region.allCases {
            XCTAssertTrue((33...39).contains(r.coordinate.latitude) && (126...130).contains(r.coordinate.longitude), r.title)
        }
    }

    // MARK: 뭐할까

    func card(_ outlook: Outdoor.Outlook?, now: Date, last: Date, free: Int? = nil) -> WhatNow.Suggestion? {
        var f = WhatNow.Facts(now: now, lastSessionAt: last)
        f.outside = outlook
        f.minutesFree = free
        return WhatNow.suggest(f, calendar: cal).first { $0.kind == .drill }
    }

    func testNiceDaySuggestsGoingOut() {
        for day in 16...22 {
            let c = card(.goOut("날이 맑아요."), now: d(day, 14), last: d(day - 1, 20))
            XCTAssertEqual(DrillCatalog.drill(c?.key ?? "")?.outdoor, true, "날이 좋으면 밖에서 하는 것")
            XCTAssertEqual(c?.detail.hasPrefix("날이 맑아요."), true)
        }
        let sameDay = card(.goOut("날이 맑아요."), now: d(16, 14), last: d(16, 8))
        XCTAssertEqual(sameDay?.title.hasPrefix("오늘은 지상 운동"), false, "오늘 이미 탔으면 더 하라고 하지 않는다")
        let night = card(.goOut("날이 맑아요."), now: d(16, 22), last: d(15, 20))
        XCTAssertNotEqual(DrillCatalog.drill(night?.key ?? "")?.outdoor, true, "밤엔 나가라고 하지 않는다")
        let short = card(.goOut("날이 맑아요."), now: d(16, 14), last: d(15, 20), free: 5)
        XCTAssertEqual(short?.detail.contains("며칠"), false, "하루 쉰 사람에게 며칠 쉬었다고 하지 않는다")
    }

    func testBadWeatherStaysHome() {
        for day in 16...22 {
            let c = card(.stayIn("밖에 비가 와요."), now: d(day, 14), last: d(day - 5, 20))
            XCTAssertEqual(DrillCatalog.drill(c?.key ?? "")?.outdoor, false)
            XCTAssertEqual(c?.detail.hasPrefix("밖에 비가 와요. 오늘은 집에서"), true)
        }
    }

    func testRegionTravelsWithBackup() {
        XCTAssertTrue(BackupSettings.portableKeys.contains(Outdoor.Region.storageKey))
    }
}
