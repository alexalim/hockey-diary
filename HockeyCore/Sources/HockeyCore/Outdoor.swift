import Foundation

/// 사는 곳의 날씨·미세먼지를 보고 '나가 볼까요'와 '집에서 해요' 중 무엇을 말할지 정한다.
/// 값은 scripts/fetch_outdoor.py가 만든 전국 파일에서 온다(날씨 기상청, 미세먼지 에어코리아). 수치는 고치지 않고 보여 준다.
public enum Outdoor {
    /// 사용자가 고르는 지역. raw 값은 파일의 시도 이름과 같다.
    public enum Region: String, CaseIterable, Sendable {
        case seoul, busan, daegu, incheon, gwangju, daejeon, ulsan, sejong, gyeonggi, gangwon
        case chungbuk, chungnam, jeonbuk, jeonnam, gyeongbuk, gyeongnam, jeju

        /// UserDefaults 키. 비어 있으면 고르지 않은 것이고, 그땐 아무것도 받지 않는다.
        public static let storageKey = "outdoor.region"

        public var title: String {
            switch self {
            case .seoul: return "서울"
            case .busan: return "부산"
            case .daegu: return "대구"
            case .incheon: return "인천"
            case .gwangju: return "광주"
            case .daejeon: return "대전"
            case .ulsan: return "울산"
            case .sejong: return "세종"
            case .gyeonggi: return "경기"
            case .gangwon: return "강원"
            case .chungbuk: return "충북"
            case .chungnam: return "충남"
            case .jeonbuk: return "전북"
            case .jeonnam: return "전남"
            case .gyeongbuk: return "경북"
            case .gyeongnam: return "경남"
            case .jeju: return "제주"
            }
        }
    }

    // MARK: 파일 모양

    public struct Hour: Codable, Equatable, Sendable {
        public var at: Date
        public var temp: Double
        /// 1 맑음 · 3 구름 많음 · 4 흐림
        public var sky: Int
        /// 0 없음 · 1 비 · 2 비/눈 · 3 눈 · 5 빗방울 · 6 빗방울/눈날림 · 7 눈날림
        public var rain: Int
        public var wind: Double?
    }

    public struct Place: Codable, Equatable, Sendable {
        public var hours: [Hour]
        public var pm10: Int?
        public var pm25: Int?
        public var airAt: Date?
    }

    public struct Snapshot: Codable, Equatable, Sendable {
        public var version: Int
        public var updatedAt: Date
        public var regions: [String: Place]

        public static func decode(_ data: Data) throws -> Snapshot {
            let d = JSONDecoder()
            d.dateDecodingStrategy = .iso8601
            return try d.decode(Snapshot.self, from: data)
        }
    }

    // MARK: 미세먼지 등급

    public enum Grade: Int, Comparable, Sendable {
        case good = 1, normal, bad, veryBad
        public static func < (a: Grade, b: Grade) -> Bool { a.rawValue < b.rawValue }

        public var title: String {
            switch self {
            case .good: return "좋음"
            case .normal: return "보통"
            case .bad: return "나쁨"
            case .veryBad: return "매우 나쁨"
            }
        }

        /// 환경부 예보 등급 기준(㎍/㎥).
        public static func pm10(_ v: Int) -> Grade { v <= 30 ? .good : v <= 80 ? .normal : v <= 150 ? .bad : .veryBad }
        public static func pm25(_ v: Int) -> Grade { v <= 15 ? .good : v <= 35 ? .normal : v <= 75 ? .bad : .veryBad }
    }

    // MARK: 지금 값

    /// 고른 지역의 지금 값. 오래된 값은 비워 둔다(어제 공기로 오늘 나가라고 하지 않게).
    public struct Reading: Equatable, Sendable {
        public var region: Region
        public var now: Hour?
        /// 지금부터 두 시간 안에 비나 눈이 오는지.
        public var wetSoon: Bool
        public var pm10: Int?
        public var pm25: Int?

        /// 둘 중 나쁜 쪽. 하나라도 모르면, 아는 쪽이 나쁠 때만 말한다.
        public var dust: Grade? {
            let a = pm10.map(Grade.pm10), b = pm25.map(Grade.pm25)
            if let a, let b { return max(a, b) }
            return (a ?? b).flatMap { $0 >= .bad ? $0 : nil }
        }

        public var weatherText: String? {
            guard let h = now else { return nil }
            let sky: String
            switch h.rain {
            case 0: sky = h.sky == 1 ? "맑음" : h.sky == 3 ? "구름 많음" : "흐림"
            case 3, 7: sky = "눈"
            case 2, 6: sky = "비나 눈"
            default: sky = "비"
            }
            return "\(Int(h.temp.rounded()))° \(sky)"
        }

        public var dustText: String? {
            var parts: [String] = []
            if let v = pm10 { parts.append("미세먼지 \(v) \(Grade.pm10(v).title)") }
            if let v = pm25 { parts.append("초미세먼지 \(v) \(Grade.pm25(v).title)") }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }

        /// 나가기 좋은지. 날씨나 먼지를 몰라서 확신이 없으면 nil(아무 말도 하지 않는다).
        public var outlook: Outlook? {
            if let dust, dust >= .bad { return .stayIn(dust == .veryBad ? "미세먼지가 아주 나빠요." : "미세먼지가 나빠요.") }
            guard let h = now else { return nil }
            if h.rain != 0 { return .stayIn([3, 7].contains(h.rain) ? "밖에 눈이 와요." : "밖에 비가 와요.") }
            if wetSoon { return .stayIn("곧 비나 눈이 올 것 같아요.") }
            if h.temp < coldBelow { return .stayIn("밖이 많이 추워요.") }
            if h.temp > hotAbove { return .stayIn("밖이 많이 더워요.") }
            if (h.wind ?? 0) >= windyFrom { return .stayIn("바람이 세게 불어요.") }
            guard let dust else { return nil }
            let air = dust == .good ? "미세먼지도 좋아요." : "미세먼지도 괜찮아요."
            return .goOut(h.sky == 1 ? "날이 맑고 \(air)" : "비 소식 없고 \(air)")
        }
    }

    public enum Outlook: Equatable, Sendable {
        case goOut(String)
        case stayIn(String)

        public var reason: String {
            switch self {
            case .goOut(let s), .stayIn(let s): return s
            }
        }
    }

    static let coldBelow = -5.0, hotAbove = 30.0, windyFrom = 9.0
    /// 미세먼지는 한 시간마다 나온다. 이보다 오래되면 쓰지 않는다.
    static let airMaxAge: TimeInterval = 3 * 3600

    public static func reading(_ s: Snapshot, region: Region, now: Date) -> Reading? {
        guard let p = s.regions[region.rawValue] else { return nil }
        // 예보 한 줄은 그 시각부터 한 시간 동안의 값이다.
        let current = p.hours.last { $0.at <= now && now.timeIntervalSince($0.at) < 3600 }
        let soon = p.hours.contains { $0.at > now && $0.at.timeIntervalSince(now) <= 2 * 3600 && $0.rain != 0 }
        let fresh = p.airAt.map { now.timeIntervalSince($0) <= airMaxAge } ?? false
        let r = Reading(region: region, now: current, wetSoon: soon, pm10: fresh ? p.pm10 : nil, pm25: fresh ? p.pm25 : nil)
        return r.now == nil && r.pm10 == nil && r.pm25 == nil ? nil : r
    }
}
