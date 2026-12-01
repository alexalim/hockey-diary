import Foundation

/// 비시즌·집 슛 연습 개수. 종류별 개수와 그날 자신감(1~5)을 남긴다.
/// 저장은 드릴 기록과 같은 자리(DrillLog)에 종류마다 한 줄씩. 그래서 기술 성장(리스트 샷 연습량 등)에도 그대로 붙는다.
public enum ShotPractice: String, CaseIterable, Sendable {
    case wrist, snap, slap, backhand

    /// 드릴 기록 키. 다른 드릴 키와 겹치지 않게 앞에 'shot-'.
    public var drillKey: String { "shot-\(rawValue)" }

    public var title: String {
        switch self {
        case .wrist: return "리스트 샷"
        case .snap: return "스냅 샷"
        case .slap: return "슬랩 샷"
        case .backhand: return "백핸드 샷"
        }
    }

    /// 이어지는 기술 사전 이름. 백핸드 샷은 사전에 없어 백핸드 패스에 잇지 않고 비운다.
    public var skillName: String {
        switch self {
        case .wrist: return "리스트 샷"
        case .snap: return "스냅 샷"
        case .slap: return "슬랩 샷"
        case .backhand: return ""
        }
    }

    public static func from(drillKey: String) -> ShotPractice? {
        allCases.first { $0.drillKey == drillKey }
    }

    /// 자신감 1~5를 고를 때 붙이는 말.
    public static func confidenceText(_ v: Int) -> String {
        switch v {
        case ...1: return "전혀 안 맞았어요"
        case 2: return "조금 맞았어요"
        case 3: return "반쯤 맞았어요"
        case 4: return "잘 맞았어요"
        default: return "아주 잘 맞았어요"
        }
    }

    public struct Entry: Equatable, Sendable {
        public var key: String
        public var amount: Int
        public var at: Date
        public var confidence: Int?
        public init(key: String, amount: Int, at: Date, confidence: Int?) {
            self.key = key; self.amount = amount; self.at = at; self.confidence = confidence
        }
    }

    public struct Summary: Equatable, Sendable {
        public var total: Int
        /// 종류별 개수(0인 종류는 뺀다). 많은 순.
        public var byType: [(ShotPractice, Int)]
        /// 자신감 평균(소수 한 자리). 적은 날이 없으면 nil.
        public var confidence: Double?
        /// 슛 연습한 날 수.
        public var days: Int

        public static func == (a: Summary, b: Summary) -> Bool {
            a.total == b.total && a.confidence == b.confidence && a.days == b.days
                && a.byType.map(\.0) == b.byType.map(\.0) && a.byType.map(\.1) == b.byType.map(\.1)
        }
    }

    /// since 이후 슛 연습 요약. 슛 키가 아닌 드릴 기록은 무시한다.
    public static func summary(_ entries: [Entry], since: Date, calendar: Calendar = .current) -> Summary {
        let mine = entries.filter { $0.at >= since && from(drillKey: $0.key) != nil }
        var by: [ShotPractice: Int] = [:]
        for e in mine { if let t = from(drillKey: e.key) { by[t, default: 0] += e.amount } }
        let ordered = allCases.compactMap { t in by[t].map { (t, $0) } }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
        // 자신감은 하루에 한 번 고르므로 날마다 한 값으로 센다(종류마다 같은 값이 여러 줄 있다).
        var perDay: [Date: Int] = [:]
        for e in mine { if let c = e.confidence { perDay[calendar.startOfDay(for: e.at)] = c } }
        let conf = perDay.isEmpty ? nil : (Double(perDay.values.reduce(0, +)) / Double(perDay.count) * 10).rounded() / 10
        return Summary(total: ordered.reduce(0) { $0 + $1.1 }, byType: ordered, confidence: conf,
                       days: Set(mine.map { calendar.startOfDay(for: $0.at) }).count)
    }
}
