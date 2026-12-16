import XCTest
import HockeyCore

// 테스트 계층: Contract + Unit — 수집 스크립트가 만든 예시 파일을 그대로 읽고, 나가라·집에서 하라를 정한다.
final class OutdoorTests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }()
    func d(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }

    /// scripts/test_fetch_outdoor.py가 같은 파일을 검사한다.
    func snapshot() throws -> Outdoor.Snapshot {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("outdoor_v1.json")
        return try Outdoor.Snapshot.decode(Data(contentsOf: url))
    }

    func reading(temp: Double = 10, sky: Int = 1, rain: Int = 0, wind: Double? = 2, wetSoon: Bool = false,
                 pm10: Int? = 20, pm25: Int? = 10) throws -> Outdoor.Reading {
        var s = try snapshot()
        var p = try XCTUnwrap(s.regions["seoul"])
        p.hours = [p.hours[0], p.hours[1]]
        p.hours[0].temp = temp; p.hours[0].sky = sky; p.hours[0].rain = rain; p.hours[0].wind = wind
        p.hours[1].rain = wetSoon ? 1 : 0
        p.pm10 = pm10; p.pm25 = pm25
        s.regions["seoul"] = p
        return try XCTUnwrap(Outdoor.reading(s, region: .seoul, now: d(16, 14, 30)))
    }

    func testReadsTheFileTheScriptMakes() throws {
        let s = try snapshot()
        XCTAssertEqual(Set(s.regions.keys), Set(Outdoor.Region.allCases.map(\.rawValue)), "파일과 앱의 지역이 다르다")
        let seoul = try XCTUnwrap(Outdoor.reading(s, region: .seoul, now: d(16, 14, 30)))
        XCTAssertEqual(seoul.weatherText, "6° 맑음")
        XCTAssertEqual(seoul.dustText, "미세먼지 30 좋음 · 초미세먼지 12 좋음")
        XCTAssertEqual(seoul.outlook, .goOut("날이 맑고 미세먼지도 좋아요."))
        XCTAssertEqual(Outdoor.reading(s, region: .busan, now: d(16, 14, 30))?.outlook, .stayIn("미세먼지가 나빠요."))
        XCTAssertEqual(Outdoor.reading(s, region: .jeju, now: d(16, 14, 30))?.outlook, .stayIn("밖에 비가 와요."))
        XCTAssertNil(Outdoor.reading(s, region: .daegu, now: d(16, 14, 30)), "값이 없는 지역은 말하지 않는다")
    }

    func testOldValuesAreNotUsed() throws {
        let s = try snapshot()
        let later = try XCTUnwrap(Outdoor.reading(s, region: .seoul, now: d(16, 16, 30)))
        XCTAssertNil(later.now, "예보가 끝난 시각")
        XCTAssertNotNil(later.pm10)
        XCTAssertNil(later.outlook, "날씨를 모르면 나가라고 하지 않는다")
        XCTAssertNil(Outdoor.reading(s, region: .seoul, now: d(17, 14)), "어제 파일")
    }

    func testGradeBoundaries() {
        XCTAssertEqual([30, 31, 80, 81, 150, 151].map(Outdoor.Grade.pm10), [.good, .normal, .normal, .bad, .bad, .veryBad])
        XCTAssertEqual([15, 16, 35, 36, 75, 76].map(Outdoor.Grade.pm25), [.good, .normal, .normal, .bad, .bad, .veryBad])
    }

    func testOutlook() throws {
        func stays(_ r: Outdoor.Reading) -> Bool { if case .stayIn? = r.outlook { return true }; return false }
        XCTAssertEqual(try reading(sky: 4, pm10: 50).outlook, .goOut("비 소식 없고 미세먼지도 괜찮아요."))
        XCTAssertTrue(stays(try reading(pm25: 40)), "초미세먼지만 나빠도 집에서")
        XCTAssertTrue(stays(try reading(wetSoon: true)))
        XCTAssertTrue(stays(try reading(temp: -8)))
        XCTAssertTrue(stays(try reading(temp: 33)))
        XCTAssertTrue(stays(try reading(wind: 12)))
        XCTAssertNil(try reading(pm25: nil).outlook, "초미세먼지를 모르면 좋다고 하지 않는다")
        XCTAssertTrue(stays(try reading(pm10: 100, pm25: nil)), "아는 쪽이 나쁘면 말한다")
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
            let c = card(.goOut("날이 맑고 미세먼지도 좋아요."), now: d(day, 14), last: d(day - 1, 20))
            XCTAssertEqual(DrillCatalog.drill(c?.key ?? "")?.outdoor, true, "날이 좋으면 밖에서 하는 것")
            XCTAssertEqual(c?.detail.hasPrefix("날이 맑고"), true)
        }
        let sameDay = card(.goOut("날이 맑아요."), now: d(16, 14), last: d(16, 8))
        XCTAssertEqual(sameDay?.title.hasPrefix("오늘은 지상 운동"), false, "오늘 이미 탔으면 더 하라고 하지 않는다")
        let night = card(.goOut("날이 맑아요."), now: d(16, 22), last: d(15, 20))
        XCTAssertNotEqual(DrillCatalog.drill(night?.key ?? "")?.outdoor, true, "밤엔 나가라고 하지 않는다")
        let short = card(.goOut("날이 맑아요."), now: d(16, 14), last: d(15, 20), free: 5)
        XCTAssertEqual(short?.detail.contains("며칠"), false, "하루 쉰 사람에게 며칠 쉬었다고 하지 않는다")
    }

    func testBadAirStaysHome() {
        for day in 16...22 {
            let c = card(.stayIn("미세먼지가 나빠요."), now: d(day, 14), last: d(day - 5, 20))
            XCTAssertEqual(DrillCatalog.drill(c?.key ?? "")?.outdoor, false)
            XCTAssertEqual(c?.detail.hasPrefix("미세먼지가 나빠요. 오늘은 집에서"), true)
        }
    }

    func testRegionTravelsWithBackup() {
        XCTAssertTrue(BackupSettings.portableKeys.contains(Outdoor.Region.storageKey))
    }
}
