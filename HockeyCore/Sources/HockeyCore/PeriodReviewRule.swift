import Foundation

/// 주간·월간 돌아보기를 언제 물을지. 한 번 한 번보다 흐름을 보라는 권고를 따른다.
/// - 끝난 기간(지난주·지난달) 중 기록이 있고 아직 돌아보지 않은 것 하나만 묻는다(밀린 것을 쌓지 않는다).
/// - 달이 바뀐 주에는 월간이 먼저(월간에 그 주가 거의 들어 있다).
public enum PeriodReviewRule {
    public enum Kind: String, Sendable, Equatable { case week, month }

    public struct Due: Equatable, Sendable {
        public var kind: Kind
        public var start: Date
        /// 끝(포함하지 않음).
        public var end: Date
        public init(kind: Kind, start: Date, end: Date) { self.kind = kind; self.start = start; self.end = end }
    }

    /// - reviewed: 이미 돌아본(건너뛴 것 포함) 기간들의 (종류, 시작).
    public static func due(now: Date, sessionDates: [Date], reviewed: [(kind: Kind, start: Date)],
                           calendar: Calendar = .current) -> Due? {
        func has(_ s: Date, _ e: Date) -> Bool { sessionDates.contains { $0 >= s && $0 < e } }
        func done(_ k: Kind, _ s: Date) -> Bool { reviewed.contains { $0.kind == k && calendar.isDate($0.start, inSameDayAs: s) } }

        if let thisMonth = calendar.dateInterval(of: .month, for: now),
           let lastMonthStart = calendar.date(byAdding: .month, value: -1, to: thisMonth.start),
           // 새 달 첫 주(7일) 안에만 월간을 묻는다. 그 뒤엔 주간으로 넘어간다.
           now < calendar.date(byAdding: .day, value: 7, to: thisMonth.start)!,
           has(lastMonthStart, thisMonth.start), !done(.month, lastMonthStart) {
            return Due(kind: .month, start: lastMonthStart, end: thisMonth.start)
        }
        if let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now),
           let lastWeekStart = calendar.date(byAdding: .day, value: -7, to: thisWeek.start),
           has(lastWeekStart, thisWeek.start), !done(.week, lastWeekStart) {
            return Due(kind: .week, start: lastWeekStart, end: thisWeek.start)
        }
        return nil
    }

    /// "지난주(11월 23일~29일)" / "11월". 조사 없이 끝나게 쓴다.
    public static func title(_ d: Due, calendar: Calendar = .current) -> String {
        switch d.kind {
        case .month:
            return "\(calendar.component(.month, from: d.start))월"
        case .week:
            let last = calendar.date(byAdding: .day, value: -1, to: d.end) ?? d.end
            let m1 = calendar.component(.month, from: d.start), m2 = calendar.component(.month, from: last)
            let a = "\(m1)월 \(calendar.component(.day, from: d.start))일"
            let b = m1 == m2 ? "\(calendar.component(.day, from: last))일" : "\(m2)월 \(calendar.component(.day, from: last))일"
            return "지난주(\(a)~\(b))"
        }
    }
}
