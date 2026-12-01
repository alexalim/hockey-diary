import Foundation

/// 기록을 놓치지 않게 마하다가 먼저 묻는 알림의 판단.
/// 가민은 Garmin Connect가 동기화해야 건강 앱에 운동을 넣는다. 그 전엔 마하다가 운동이 있었는지 모른다.
/// 그래서 '운동이 들어오면 알림'만으론 비고, 끝났을 시간에 먼저 묻는다.
public enum RecordReminder {
    /// 평소 타는 자리: 요일(1=일 … 7=토)과 하루 중 시작·끝(분).
    public struct Slot: Equatable, Sendable {
        public var weekday: Int
        public var startMinute: Int
        public var endMinute: Int
        public init(weekday: Int, startMinute: Int, endMinute: Int) {
            self.weekday = weekday; self.startMinute = startMinute; self.endMinute = endMinute
        }
    }

    /// 최근 weeks주 기록에서 minWeeks주 이상 같은 요일에 탄 자리. 시작·끝은 그 요일 기록들의 가운데 값.
    public static func usualSlots(_ sessions: [TimeSpan], now: Date, weeks: Int = 8, minWeeks: Int = 3,
                                  calendar: Calendar = .current) -> [Slot] {
        guard let from = calendar.date(byAdding: .day, value: -7 * weeks, to: now) else { return [] }
        let recent = sessions.filter { $0.start >= from && $0.start <= now }
        let byDay = Dictionary(grouping: recent) { calendar.component(.weekday, from: $0.start) }
        func minute(_ d: Date) -> Int { calendar.component(.hour, from: d) * 60 + calendar.component(.minute, from: d) }
        func median(_ v: [Int]) -> Int { let s = v.sorted(); return s[s.count / 2] }
        return byDay.compactMap { day, list in
            let distinctWeeks = Set(list.map { calendar.dateInterval(of: .weekOfYear, for: $0.start)?.start ?? $0.start }).count
            guard distinctWeeks >= minWeeks else { return nil }
            // 자정을 넘기는 기록은 끝을 그날 24시로 자른다.
            let ends = list.map { calendar.isDate($0.end, inSameDayAs: $0.start) ? minute($0.end) : 24 * 60 }
            return Slot(weekday: day, startMinute: median(list.map { minute($0.start) }), endMinute: median(ends))
        }
        .sorted { $0.weekday < $1.weekday }
    }

    /// 이 운동이 평소 타는 자리와 겹치나(요일 같고, 시작이 평소 시작~끝 ±slack분 안).
    /// 가민에서 하키가 아닌 종목('기타')으로 기록한 운동을 하키로 볼지 정할 때 쓴다.
    public static func matchesUsual(_ span: TimeSpan, slots: [Slot], slack: Int = 90, calendar: Calendar = .current) -> Bool {
        let day = calendar.component(.weekday, from: span.start)
        let m = calendar.component(.hour, from: span.start) * 60 + calendar.component(.minute, from: span.start)
        return slots.contains { $0.weekday == day && m >= $0.startMinute - slack && m <= $0.endMinute + slack }
    }

    /// 앞으로 days일 동안 평소 타는 요일마다 '평소 끝 + 60분'에 한 번. 이미 지났거나 그날 기록이 있으면 뺀다.
    /// 밤 11시 30분을 넘기면 11시 30분에(자는 시간에 울리지 않게).
    public static func usualFires(slots: [Slot], recordedDays: [Date], now: Date, days: Int = 7,
                                  calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let recorded = Set(recordedDays.map { calendar.startOfDay(for: $0) })
        return (0..<days).compactMap { i -> Date? in
            guard let day = calendar.date(byAdding: .day, value: i, to: today),
                  let slot = slots.first(where: { $0.weekday == calendar.component(.weekday, from: day) }),
                  !recorded.contains(day) else { return nil }
            let minute = min(slot.endMinute + 60, 23 * 60 + 30)
            guard let fire = calendar.date(byAdding: .minute, value: minute, to: day), fire > now else { return nil }
            return fire
        }
    }

    public struct EventFire: Equatable, Sendable {
        public var id: String
        public var at: Date
    }

    /// 팀 일정이 끝나고 30분 뒤. 이미 기록과 이어졌거나 지난 것, 2주 넘게 남은 것은 뺀다.
    public static func eventFires(_ events: [(id: String, end: Date, linked: Bool)], now: Date) -> [EventFire] {
        events.compactMap { e in
            let at = e.end.addingTimeInterval(30 * 60)
            guard !e.linked, at > now, at.timeIntervalSince(now) <= 14 * 24 * 3600 else { return nil }
            return EventFire(id: e.id, at: at)
        }
        .sorted { $0.at < $1.at }
    }

    /// 같은 날 팀 일정 알림이 있으면 평소 요일 알림은 뺀다(한 번만 묻는다).
    public static func dropUsualOnEventDays(_ usual: [Date], events: [EventFire], calendar: Calendar = .current) -> [Date] {
        usual.filter { u in !events.contains { calendar.isDate($0.at, inSameDayAs: u) } }
    }
}
