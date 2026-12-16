import Foundation

/// 챙겨 주는 한마디: 타러 가기 전 먹을 것, 타고 난 뒤 물. 지상 운동은 '뭐할까'(WhatNow)가 권한다.
/// 잔소리가 되지 않게 타기 전 알림은 하루 한 번만, 자는 시간엔 보내지 않는다.
public enum CareNudge {
    public struct Fire: Equatable, Sendable {
        public var at: Date
        /// 팀 일정이면 true(확실히 타러 간다). 평소 타는 요일로 짐작한 거면 false라 말투를 달리한다.
        public var planned: Bool
        public init(at: Date, planned: Bool) { self.at = at; self.planned = planned }

        public var title: String { planned ? "곧 타러 가네요" : "오늘 타는 날이죠?" }
        public var body: String { "출발 전에 가볍게 뭐 좀 먹고, 물도 챙겨요." }
    }

    /// 타기 몇 분 전에 말할지.
    public static let leadMinutes = 120
    /// 이 시각 전에는 울리지 않는다(새벽 수업 두 시간 전은 자는 시간).
    public static let earliestHour = 8

    /// 앞으로 days일, 하루에 한 번. 팀 일정이 있는 날은 첫 일정, 없으면 평소 타는 시간 기준.
    /// 평소 시간은 짐작이라 그날 이미 탄 기록이 있으면 뺀다.
    public static func beforeIce(slots: [RecordReminder.Slot], eventStarts: [Date], recordedDays: [Date], now: Date,
                                 days: Int = 7, calendar: Calendar = .current) -> [Fire] {
        let today = calendar.startOfDay(for: now)
        let recorded = Set(recordedDays.map { calendar.startOfDay(for: $0) })
        return (0..<days).compactMap { i -> Fire? in
            guard let day = calendar.date(byAdding: .day, value: i, to: today) else { return nil }
            let start: Date, planned: Bool
            if let event = eventStarts.filter({ calendar.isDate($0, inSameDayAs: day) }).min() {
                start = event; planned = true
            } else if !recorded.contains(day),
                      let slot = slots.first(where: { $0.weekday == calendar.component(.weekday, from: day) }),
                      let usual = calendar.date(byAdding: .minute, value: slot.startMinute, to: day) {
                start = usual; planned = false
            } else {
                return nil
            }
            let at = start.addingTimeInterval(Double(-leadMinutes) * 60)
            guard at > now, calendar.isDate(at, inSameDayAs: day),
                  calendar.component(.hour, from: at) >= earliestHour else { return nil }
            return Fire(at: at, planned: planned)
        }
    }

    /// 저장 완료 화면의 한마디. 방금 탄 기록일 때만(끝난 지 3시간 안). 지난 기록을 나중에 적을 땐 말하지 않는다.
    public static func afterIce(start: Date, end: Date, now: Date) -> String? {
        guard start <= now, now.timeIntervalSince(end) <= 3 * 3600 else { return nil }
        return "고생했어요. 물 한 잔 마셔요."
    }
}
