import Foundation

/// 잴 수 있는 목표: "엣지 연습 10분"을 "3주 안에 9번". 횟수는 저장하지 않고, 목표를 체크한 기록을 매번 센다
/// (따로 센 숫자는 기록을 지우면 어긋난다).
public enum GoalPlan {
    public enum Status: Equatable, Sendable {
        /// 다 채웠다.
        case done
        /// 기간 안, 지금 속도면 채운다.
        case onTrack
        /// 기간 안, 지금 속도로는 모자란다.
        case behind
        /// 기간이 끝났는데 못 채웠다.
        case missed
    }

    public struct Progress: Equatable, Sendable {
        public var done: Int
        public var target: Int
        public var daysLeft: Int
        public var status: Status
        /// 0~1
        public var fraction: Double { target == 0 ? 0 : min(1, Double(done) / Double(target)) }
    }

    /// - doneDates: 이 목표를 체크한 기록의 날짜들. 기간 밖은 세지 않는다.
    public static func progress(doneDates: [Date], target: Int, start: Date, deadline: Date, now: Date,
                                calendar: Calendar = .current) -> Progress {
        let s = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: deadline)
        let endExclusive = calendar.date(byAdding: .day, value: 1, to: endDay) ?? deadline
        let done = doneDates.filter { $0 >= s && $0 < endExclusive }.count
        let today = calendar.startOfDay(for: now)
        let left = max(0, calendar.dateComponents([.day], from: today, to: endDay).day ?? 0)
        let status: Status
        if done >= target { status = .done }
        else if today > endDay { status = .missed }
        else {
            // 지나간 날 비율만큼은 채웠어야 한다(오늘 포함). 처음 며칠은 너그럽게: 기대치를 내림.
            let total = max(1, (calendar.dateComponents([.day], from: s, to: endDay).day ?? 0) + 1)
            let passed = min(total, max(1, (calendar.dateComponents([.day], from: s, to: today).day ?? 0) + 1))
            let expected = Int((Double(target) * Double(passed) / Double(total)).rounded(.down))
            status = done >= expected ? .onTrack : .behind
        }
        return Progress(done: done, target: target, daysLeft: left, status: status)
    }

    /// "9번 중 5번 · 12일 남음". 끝났으면 남은 날 대신 결과.
    public static func text(_ p: Progress) -> String {
        switch p.status {
        case .done: return "\(p.target)번 중 \(p.done)번 · 다 채웠어요"
        case .missed: return "\(p.target)번 중 \(p.done)번 · 기간이 끝났어요"
        case .onTrack, .behind:
            return "\(p.target)번 중 \(p.done)번 · " + (p.daysLeft == 0 ? "오늘까지" : "\(p.daysLeft)일 남음")
        }
    }

    /// 상태 한 줄(응원·안내). 하라 말라 하지 않는다.
    public static func hint(_ p: Progress) -> String {
        switch p.status {
        case .done: return "목표를 채웠어요. 새 목표를 정해 보세요."
        case .onTrack: return "지금 속도면 채워요."
        case .behind:
            let need = p.target - p.done
            return p.daysLeft == 0 ? "오늘 \(need)번 더 하면 채워요." : "남은 \(p.daysLeft)일 동안 \(need)번 더 하면 채워요."
        case .missed: return "다시 정하거나 횟수를 줄여 보세요."
        }
    }

    /// 기간(주) → 마감일. 시작일 포함 7×주 일째.
    public static func deadline(start: Date, weeks: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 7 * max(1, weeks) - 1, to: calendar.startOfDay(for: start)) ?? start
    }
}
