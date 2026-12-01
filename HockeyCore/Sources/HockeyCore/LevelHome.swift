import Foundation

/// 실력 레벨에 따라 홈이 다르게 보이는 것. 예전엔 레벨이 기록 칸 개수·퀘스트 목표만 바꿔서
/// 레벨을 바꿔도 홈에서 달라지는 게 하나도 없었다.
public enum LevelHome {
    /// 홈 '바로 기록하기' 칸.
    public enum Quick: String, Sendable, Equatable { case record, game, journal, drill, scoreboard }

    /// 초급·중급은 수업·연습 위주라 기록·드릴이 앞, 고급 이상은 경기 위주라 경기 리뷰·점수판이 앞.
    public static func quickOrder(_ level: PlayerLevel?) -> [Quick] {
        switch level {
        case .seasoned, .expert, .elite: return [.game, .scoreboard, .record, .drill]
        case .starter, .growing, .none: return [.record, .drill, .journal, .game]
        }
    }

    /// 레벨 맞춤 추천 카드.
    public struct Focus: Equatable, Sendable {
        public var title: String
        public var detail: String
        /// 이 레벨에 권하는 기술(기술 사전 이름).
        public var skills: [String]
        /// 최근 경기 기록 요약을 같이 보여 줄지(고수·엘리트).
        public var showsGameStats: Bool
    }

    public static func focus(_ level: PlayerLevel?) -> Focus? {
        guard let level else { return nil }
        let t = "\(level.title) 추천"
        switch level {
        case .starter:
            return Focus(title: "\(t) · 먼저 익힐 기술", detail: "멈추기부터 익히면 나머지가 쉬워져요.",
                         skills: ["하키 스톱", "크로스오버", "백워드 스케이팅"], showsGameStats: false)
        case .growing:
            return Focus(title: "\(t) · 퍽 다루기", detail: "타는 게 편해졌으면 퍽을 보지 않고 다루는 연습을 해요.",
                         skills: ["퍽 드리블", "포핸드 패스", "백핸드 패스"], showsGameStats: false)
        case .seasoned:
            return Focus(title: "\(t) · 슈팅과 자리 잡기", detail: "경기에서 바로 쓰는 기술이에요.",
                         skills: ["리스트 샷", "스냅 샷", "포지셔닝"], showsGameStats: false)
        case .expert:
            return Focus(title: "\(t) · 경기 기록 보기", detail: "최근 경기 숫자로 흐름을 봐요.",
                         skills: ["피벗", "페이스오프"], showsGameStats: true)
        case .elite:
            return Focus(title: "\(t) · 경기 기록 보기", detail: "숫자는 짧게, 경기 회고는 길게 남겨 보세요.",
                         skills: ["슬랩 샷"], showsGameStats: true)
        }
    }

    /// 인사말 아래 레벨 표시. "고수 · 구력 약 6년". 레벨을 안 골랐으면 없음.
    public static func badge(level: PlayerLevel?, startYear: Int?, now: Date = Date(), calendar: Calendar = .current) -> String? {
        guard let level else { return nil }
        guard let startYear else { return level.title }
        return "\(level.title) · \(HockeyStart.careerText(startYear: startYear, now: now, calendar: calendar))"
    }

    /// 최근 경기 요약(고수·엘리트 추천 카드).
    public struct GameSummary: Equatable, Sendable {
        public var games: Int
        public var goals: Int
        public var assists: Int
        public init(games list: [(goals: Int?, assists: Int?)]) {
            games = list.count
            goals = list.compactMap(\.goals).reduce(0, +)
            assists = list.compactMap(\.assists).reduce(0, +)
        }
        /// 경기당 포인트(골+어시). 경기가 없으면 "-".
        public var pointsPerGameText: String {
            games == 0 ? "-" : String(format: "%.1f", Double(goals + assists) / Double(games))
        }
    }
}
