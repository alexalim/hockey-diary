import Foundation
import SwiftData
import UserNotifications
import HockeyCore

/// 챙김 알림: 타러 가기 두 시간 전에 한 번 "뭐 좀 먹고 물도 챙겨요". 하루 한 번까지(규칙은 CareNudge).
/// 기기 알림만 쓴다(서버 없음). 때가 지나면 쓸모없는 말이라 알림함에는 남기지 않는다.
enum CareReminderService {
    static let enabledKey = "careReminder"
    private static let prefix = "care-before-ice-"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// 앱이 켜질 때·기록을 저장할 때·팀 일정이나 쉬는 중이 바뀔 때 다시 짠다.
    @MainActor
    static func reschedule(_ context: ModelContext, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        let d = UserDefaults.standard
        let mode = UseMode.resolve(raw: d.string(forKey: UseMode.key) ?? "", legacyPrestarter: false)
        guard isEnabled, mode.shows(.hockeyEntries), !RestPrefs.isResting(d.string(forKey: RestPrefs.key) ?? "[]") else { return }

        let cal = Calendar.current
        for f in fires(context, now: now) {
            let c = UNMutableNotificationContent()
            c.title = f.title
            c.body = f.body
            c.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: f.at)
            // 이름을 날짜로 지어 같은 날 두 번 예약되지 않게 한다.
            let day = Int(cal.startOfDay(for: f.at).timeIntervalSince1970)
            try? await center.add(UNNotificationRequest(identifier: prefix + "\(day)", content: c,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }

    /// 저장된 기록과 팀 일정으로 계산한 알림 시각.
    @MainActor
    static func fires(_ context: ModelContext, now: Date) -> [CareNudge.Fire] {
        let sessions = (try? context.fetch(FetchDescriptor<Session>())) ?? []
        let events = (try? context.fetch(FetchDescriptor<TeamEvent>())) ?? []
        return CareNudge.beforeIce(
            slots: RecordReminder.usualSlots(sessions.map { TimeSpan(start: $0.startsAt, end: $0.endsAt) }, now: now),
            eventStarts: events.filter { $0.sessionID == nil }.map(\.at),
            recordedDays: sessions.map(\.startsAt), now: now)
    }
}
