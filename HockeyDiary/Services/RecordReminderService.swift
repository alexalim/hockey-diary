import Foundation
import SwiftData
import UserNotifications
import HockeyCore

/// 기록 알림: 팀 일정이 끝나고 30분 뒤, 평소 타는 요일 밤(평소 끝 + 1시간)에 아직 기록이 없으면 한 번 묻는다.
/// 가민은 Garmin Connect를 열어야 건강 앱에 운동이 들어오므로, 알림 글에 그것을 적는다.
/// 기기 알림만 쓴다(서버 없음). 앱이 켜질 때·기록을 저장할 때 다시 짠다. 쉬는 중이면 안 울린다.
enum RecordReminderService {
    static let enabledKey = "recordReminder"
    private static let prefix = "record-reminder-"
    /// 알림을 눌렀을 때 그 팀 일정으로 기록을 열기 위한 키.
    static let eventKey = "recordReminderEvent"
    static let usualKey = "recordReminderUsualAt"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    @MainActor
    static func reschedule(_ context: ModelContext, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        let d = UserDefaults.standard
        let mode = UseMode.resolve(raw: d.string(forKey: UseMode.key) ?? "", legacyPrestarter: false)
        // 바꾸기 전에 이미 울린 예약은 알림함으로 옮긴다(지우면 이력이 사라진다).
        guard isEnabled, mode.shows(.hockeyEntries), !RestPrefs.isResting(d.string(forKey: RestPrefs.key) ?? "[]") else {
            InboxStore.replacePlans(kind: .recordReminder, with: [], context: context, now: now)
            return
        }
        var plans: [InboxRule.Plan] = []

        let sessions = (try? context.fetch(FetchDescriptor<Session>())) ?? []
        let spans = sessions.map { TimeSpan(start: $0.startsAt, end: $0.endsAt) }
        let slots = RecordReminder.usualSlots(spans, now: now)
        let events = ((try? context.fetch(FetchDescriptor<TeamEvent>())) ?? []).filter { $0.at > now.addingTimeInterval(-6 * 3600) }
        let eventFires = RecordReminder.eventFires(
            events.map { (id: $0.id.uuidString, end: $0.at.addingTimeInterval(Double($0.minutes) * 60), linked: $0.sessionID != nil) }, now: now)
        let usual = RecordReminder.dropUsualOnEventDays(
            RecordReminder.usualFires(slots: slots, recordedDays: sessions.map(\.startsAt), now: now), events: eventFires)

        let cal = Calendar.current
        for f in eventFires {
            guard let e = events.first(where: { $0.id.uuidString == f.id }) else { continue }
            let c = UNMutableNotificationContent()
            c.title = "\(e.title), 끝났어요?"
            c.body = "가민을 썼다면 Garmin Connect를 한 번 열어 주세요. 누르면 이 일정으로 채운 기록이 열려요."
            c.sound = .default
            c.userInfo = [eventKey: f.id]
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: f.at)
            try? await center.add(UNNotificationRequest(identifier: prefix + "event-" + f.id, content: c,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            plans.append(.init(id: "record-event-\(f.id)-\(Int(f.at.timeIntervalSince1970))", kind: InboxRule.Kind.recordReminder.rawValue,
                               at: f.at, title: c.title, body: c.body, eventID: f.id))
        }
        for at in usual {
            let c = UNMutableNotificationContent()
            c.title = "오늘 하키 했어요?"
            c.body = "가민을 썼다면 Garmin Connect를 한 번 열어 주세요. 운동 시간이 건강 앱으로 넘어오면 마하다 홈에서 바로 기록할 수 있어요."
            c.sound = .default
            c.userInfo = [usualKey: at.timeIntervalSince1970]   // 누르면 그날 기록 화면을 연다
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            try? await center.add(UNNotificationRequest(identifier: prefix + "usual-\(Int(at.timeIntervalSince1970))", content: c,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            plans.append(.init(id: "record-usual-\(Int(at.timeIntervalSince1970))", kind: InboxRule.Kind.recordReminder.rawValue,
                               at: at, title: c.title, body: c.body))
        }
        InboxStore.replacePlans(kind: .recordReminder, with: plans, context: context, now: now)
    }
}
