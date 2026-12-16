import Foundation

/// 사는 곳의 날씨를 보고 '나가 볼까요'와 '집에서 해요' 중 무엇을 말할지 정한다.
/// 값은 앱이 애플 날씨(WeatherKit)에서 받아 시간별로 넘긴다. 미세먼지는 애플 날씨에 없어 다루지 않는다.
public enum Outdoor {
    /// 사용자가 고르는 지역(시도).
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

        /// 날씨를 볼 대표 도시(시청·도청이 있는 곳). 애플 날씨에는 이 좌표만 보낸다 — 사용자의 실제 위치가 아니다.
        public var coordinate: (latitude: Double, longitude: Double) {
            switch self {
            case .seoul: return (37.5665, 126.9780)
            case .busan: return (35.1796, 129.0756)
            case .daegu: return (35.8714, 128.6014)
            case .incheon: return (37.4563, 126.7052)
            case .gwangju: return (35.1595, 126.8526)
            case .daejeon: return (36.3504, 127.3845)
            case .ulsan: return (35.5384, 129.3114)
            case .sejong: return (36.4800, 127.2890)
            case .gyeonggi: return (37.2636, 127.0286)
            case .gangwon: return (37.8813, 127.7298)
            case .chungbuk: return (36.6424, 127.4890)
            case .chungnam: return (36.6588, 126.6728)
            case .jeonbuk: return (35.8242, 127.1480)
            case .jeonnam: return (34.8161, 126.4629)
            case .gyeongbuk: return (36.5684, 128.7294)
            case .gyeongnam: return (35.2280, 128.6811)
            case .jeju: return (33.4996, 126.5312)
            }
        }
    }

    // MARK: 지금 값

    public enum Sky: Sendable { case clear, partlyCloudy, cloudy }
    public enum Wet: Sendable { case none, rain, snow, mixed }

    /// 그 시각부터 한 시간 동안의 날씨. 기온은 섭씨, 바람은 초속(m).
    public struct Hour: Equatable, Sendable {
        public var at: Date
        public var temp: Double
        public var sky: Sky
        public var wet: Wet
        public var wind: Double

        public init(at: Date, temp: Double, sky: Sky, wet: Wet = .none, wind: Double = 0) {
            self.at = at; self.temp = temp; self.sky = sky; self.wet = wet; self.wind = wind
        }
    }

    public struct Reading: Equatable, Sendable {
        public var now: Hour
        /// 지금부터 두 시간 안에 비나 눈이 오는지.
        public var wetSoon: Bool

        public var text: String {
            let sky: String
            switch (now.wet, now.sky) {
            case (.rain, _): sky = "비"
            case (.snow, _): sky = "눈"
            case (.mixed, _): sky = "비나 눈"
            case (.none, .clear): sky = "맑음"
            case (.none, .partlyCloudy): sky = "구름 조금"
            case (.none, .cloudy): sky = "흐림"
            }
            return "\(Int(now.temp.rounded()))° \(sky)"
        }

        public var outlook: Outlook {
            switch now.wet {
            case .rain: return .stayIn("밖에 비가 와요.")
            case .snow: return .stayIn("밖에 눈이 와요.")
            case .mixed: return .stayIn("밖에 비나 눈이 와요.")
            case .none: break
            }
            if wetSoon { return .stayIn("곧 비나 눈이 올 것 같아요.") }
            if now.temp < coldBelow { return .stayIn("밖이 많이 추워요.") }
            if now.temp > hotAbove { return .stayIn("밖이 많이 더워요.") }
            if now.wind >= windyFrom { return .stayIn("바람이 세게 불어요.") }
            return .goOut(now.sky == .clear ? "날이 맑아요." : "비 소식이 없어요.")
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

    /// 지금 시각이 든 예보가 없으면(오래된 값) nil. 어제 날씨로 나가라고 하지 않는다.
    public static func reading(_ hours: [Hour], now: Date) -> Reading? {
        guard let current = hours.last(where: { $0.at <= now && now.timeIntervalSince($0.at) < 3600 }) else { return nil }
        let soon = hours.contains { $0.at > now && $0.at.timeIntervalSince(now) <= 2 * 3600 && $0.wet != .none }
        return Reading(now: current, wetSoon: soon)
    }
}
