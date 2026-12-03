import Foundation

/// 홈 오른쪽 위 알림 목록(알림함)의 규칙. 알림은 iOS 알림 센터가 아니라 앱 상태에서 만든다
/// (알림 센터는 사용자가 지우거나 누르면 사라져 이력에 구멍이 난다).
/// 알림마다 고정 키를 주고, 한 번 생긴 키는 다시 만들지 않는다(읽은 알림이 되살아나지 않게).
public enum InboxRule {
    public enum Kind: String, Sendable, CaseIterable {
        case workout, teamReminder, recordReminder, healthCheck, review, goalDue, goalDone, badge
    }

    public static func workoutKey(_ id: String) -> String { "workout-\(id)" }
    public static func reminderKey(_ id: String) -> String { "reminder-\(id)" }
    public static func reviewKey(kind: String, start: Date) -> String { "review-\(kind)-\(Int(start.timeIntervalSince1970))" }
    public static func goalKey(_ id: String, done: Bool) -> String { "goal-\(id)-\(done ? "done" : "due3")" }
    public static func badgeKey(_ sticker: String) -> String { "badge-\(sticker)" }
    /// 연결 점검은 한 번만(같은 말을 2주마다 반복하지 않는다).
    public static let healthCheckKey = "health-check"

    /// 건강 앱을 연결했고 최근 14일에 마하다 기록은 있는데, 건강 앱 운동은 하나도 안 읽혔다.
    /// iOS는 읽기 권한이 없어도 빈 결과만 주므로 '권한 없음'과 '동기화 안 됨'을 가를 수 없다 — 그래서
    /// 단정하지 않고 '안 보여요'로 묻는다. 시계 없이 잠만 보려고 연결한 사람은 기록이 없으면 묻지 않는다.
    public static func healthCheckDue(healthOn: Bool, workoutsRead14d: Int, sessions14d: Int) -> Bool {
        healthOn && workoutsRead14d == 0 && sessions14d > 0
    }

    /// 목표 알림: 다 채웠으면 '달성', 아니면 마감 3일 안(0~3일 남음)일 때 '마감 임박'.
    public static func goalKinds(_ p: GoalPlan.Progress) -> [Kind] {
        switch p.status {
        case .done: return [.goalDone]
        case .onTrack, .behind: return p.daysLeft <= 3 ? [.goalDue] : []
        case .missed: return []
        }
    }

    /// 예약해 둔 알림(팀 경기 이틀 전·운동 끝나면 기록) 중 울릴 시각이 지난 것.
    public struct Plan: Codable, Equatable, Sendable {
        public var id: String
        public var kind: String
        public var at: Date
        public var title: String
        public var body: String
        /// 누르면 열 팀 일정(있으면).
        public var eventID: String?
        public init(id: String, kind: String, at: Date, title: String, body: String, eventID: String? = nil) {
            self.id = id; self.kind = kind; self.at = at; self.title = title; self.body = body; self.eventID = eventID
        }
    }

    public static func fired(_ plans: [Plan], now: Date) -> [Plan] { plans.filter { $0.at <= now } }
}
