import Foundation

/// 앱스토어 별점을 언제 부탁할지. 이 앱에서 '리뷰'는 경기 돌아보기라서 이름을 AppRating으로 둔다.
/// 하키 기록을 저장한 순간(저장 완료 화면)이 쌓였을 때만 묻고, 같은 버전에서는 다시 묻지 않는다.
/// iOS도 1년에 3번까지만 창을 띄우므로, 아낄 기회를 엉뚱한 순간에 쓰지 않으려는 규칙이다.
public enum AppRating {
    /// 기기에 저장하는 상태(UserDefaults에 JSON).
    public struct State: Codable, Equatable, Sendable {
        public var savedSessions: Int
        public var lastAskedVersion: String?
        public var lastAskedAt: Date?

        public init(savedSessions: Int = 0, lastAskedVersion: String? = nil, lastAskedAt: Date? = nil) {
            self.savedSessions = savedSessions
            self.lastAskedVersion = lastAskedVersion
            self.lastAskedAt = lastAskedAt
        }
    }

    /// 기록을 이만큼 저장해야 묻는다. 처음 한두 번은 앱을 알아 가는 중이라 세 번으로 둔다.
    public static let requiredSessions = 3
    /// 버전이 바뀌어도 이 기간 안에는 다시 묻지 않는다(업데이트가 잦아도 귀찮지 않게).
    public static let minimumInterval: TimeInterval = 90 * 24 * 60 * 60

    public static func recordingSavedSession(_ state: State) -> State {
        var next = state
        next.savedSessions += 1
        return next
    }

    public static func shouldAsk(_ state: State, version: String, now: Date) -> Bool {
        guard state.savedSessions >= requiredSessions, state.lastAskedVersion != version else { return false }
        if let last = state.lastAskedAt, now.timeIntervalSince(last) < minimumInterval { return false }
        return true
    }

    /// 물어본 뒤의 상태. 다음 버전에서도 처음부터 다시 쌓아야 묻는다.
    public static func asked(_ state: State, version: String, now: Date) -> State {
        State(savedSessions: 0, lastAskedVersion: version, lastAskedAt: now)
    }
}
