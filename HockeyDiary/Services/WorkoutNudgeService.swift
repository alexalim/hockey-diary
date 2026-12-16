import Foundation
import SwiftUI
import HealthKit
import SwiftData
import UIKit
import UserNotifications
import HockeyCore

/// 기록 안 된 건강 앱 하키 운동 한 건. 홈 카드와 알림이 이걸 들고 기록 화면을 연다.
struct UnloggedWorkout: Identifiable, Hashable {
    var id: String
    var start: Date
    var end: Date
    var activityName: String
    var source: String

    var minutes: Int { max(1, Int((end.timeIntervalSince(start) / 60).rounded())) }
    /// "오늘" · "어제" · "11월 28일 (금)"
    var dayWord: String {
        Calendar.current.isDateInToday(start) ? "오늘"
            : Calendar.current.isDateInYesterday(start) ? "어제"
            : start.formatted(.dateTime.month().day().weekday(.abbreviated))
    }
    /// "어제 20:10 · 하키 80분"
    var summary: String {
        "\(dayWord) \(start.formatted(date: .omitted, time: .shortened)) · \(activityName) \(minutesText(minutes))"
    }
}

/// 워치·가민이 건강 앱에 하키 운동을 넣으면 알아채고 "기록할까요?"를 묻는다.
/// - 앱이 꺼져 있어도 iOS가 깨워 준다(HealthKit 백그라운드 전달). 그때 기기 알림을 하나 띄운다.
/// - 앱을 열면 홈 카드로도 보인다(알림을 놓쳤거나 꺼 둔 사람).
/// 운동 데이터는 저장하지 않는다. 기억하는 건 '이미 알린 id'와 '아니에요로 넘긴 id'뿐이다.
@MainActor
@Observable
final class WorkoutNudgeService {
    static let shared = WorkoutNudgeService()
    static let notifyKey = "workoutNudgeNotify"
    private static let skippedKey = "workoutNudgeSkipped"
    private static let notifiedKey = "workoutNudgeNotified"
    private static let idPrefix = "workout-nudge-"

    /// 홈 카드에 보일 것(최근 것부터).
    private(set) var pending: [UnloggedWorkout] = []
    /// 알림을 눌러 열어야 할 운동. RootView가 기록 화면을 열고 nil로 되돌린다.
    var opened: UnloggedWorkout?
    /// 기록 알림(팀 일정 끝)을 눌러 열어야 할 일정. RootView가 그 일정으로 기록을 열고 nil로 되돌린다.
    var openedEventID: UUID?
    /// 평소 타는 날 기록 알림을 눌렀을 때 그 알림 시각. RootView가 그날 기록을 열고 nil로 되돌린다.
    var openedUsualAt: Date?

    private var container: ModelContainer?
    private var observing = false
    private let store = HKHealthStore()

    static var notifyEnabled: Bool { UserDefaults.standard.bool(forKey: notifyKey) }
    /// 데일리 기록 모드면 운동을 하키 기록 대신 그날 일기로 남긴다(UseMode 표의 workoutAsHockey).
    private static var asHockey: Bool {
        UseMode.resolve(raw: UserDefaults.standard.string(forKey: UseMode.key) ?? "", legacyPrestarter: false).shows(.workoutAsHockey)
    }
    private var healthOn: Bool { UserDefaults.standard.bool(forKey: HealthPrefs.enabledKey) && HealthService.shared.isAvailable }

    /// 앱이 켜질 때(백그라운드로 깨워진 때 포함) 한 번 부른다.
    func start(container: ModelContainer) {
        self.container = container
        UNUserNotificationCenter.current().delegate = NudgeNotificationDelegate.shared
        observe()
    }

    /// 건강 앱에 운동이 들어오면 불린다. 건강 연결을 켠 뒤에도 부른다.
    func observe() {
        guard healthOn, !observing, !Self.demo, !DemoData.isEnabled else { return }
        observing = true
        let type = HKObjectType.workoutType()
        let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            Task { @MainActor in
                // 잠긴 채 깨워지면 건강 데이터를 못 읽는다(보호된 데이터). 그땐 잠금이 풀릴 때 한 번 더 본다.
                // completion은 그래도 부른다: 안 부르면 HealthKit이 다시 깨우다 몇 번 뒤엔 백그라운드 전달을 멈춘다.
                if !(await WorkoutNudgeService.shared.refresh(notify: true)) { WorkoutNudgeService.shared.retryWhenUnlocked() }
                completion()
            }
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: type, frequency: .immediate) { _, _ in }
    }

    /// 다시 판정한다. notify면 아직 안 알린 운동을 기기 알림으로 띄운다(앱을 보고 있으면 카드로 충분해 띄우지 않는다).
    /// 건강 앱을 못 읽었으면 false. 그땐 '운동 없음'으로 덮지 않고 지금 카드를 그대로 둔다(알린 것으로도 적지 않는다).
    @discardableResult
    func refresh(notify: Bool = false) async -> Bool {
        guard let container else { return true }
        if Self.demo { pending = demoFiltered(container); return true }
        guard healthOn else { pending = []; return true }
        let now = Date()
        let raw: [HealthWorkout]
        do {
            raw = try await HealthService.shared.workouts(from: now.addingTimeInterval(-WorkoutNudge.lookback - 6 * 3600), to: now)
        } catch {
            return false
        }
        pending = Self.judge(raw.map {
            UnloggedWorkout(id: $0.id.uuidString, start: $0.start, end: $0.end, activityName: $0.activityName, source: $0.source)
        }, context: container.mainContext, now: now)
        if notify, Self.notifyEnabled, UIApplication.shared.applicationState != .active { await post() }
        return true
    }

    private var unlockObserver: NSObjectProtocol?

    /// 잠금이 풀리면 한 번 더 읽어 알린다. 앱이 그 사이 멈춰 있으면 못 받을 수 있고, 그래도 앱을 열면 홈 카드로 보인다.
    func retryWhenUnlocked() {
        guard unlockObserver == nil else { return }
        unlockObserver = NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                                                object: nil, queue: .main) { _ in
            Task { @MainActor in
                let me = WorkoutNudgeService.shared
                if let o = me.unlockObserver { NotificationCenter.default.removeObserver(o) }
                me.unlockObserver = nil
                await me.refresh(notify: true)
            }
        }
    }

    /// '아니에요': 다시 묻지 않는다.
    func skip(_ w: UnloggedWorkout) {
        var s = Self.ids(Self.skippedKey)
        s.insert(w.id)
        Self.save(s, Self.skippedKey)
        pending.removeAll { $0.id == w.id }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.idPrefix + w.id])
    }

    /// '아니에요'로 넘긴 운동인지.
    func wasSkipped(_ id: String) -> Bool { Self.ids(Self.skippedKey).contains(id) }

    /// 기록을 저장했거나 지웠을 때 카드를 다시 맞춘다.
    func recheck() {
        guard let container else { return }
        pending = Self.judge(pending, context: container.mainContext, now: Date())
    }

    /// 이 운동을 이미 기록했는지. 남아 있던 알림을 다시 누르면 새 기록이 또 생겼다(빌드 157 제보).
    static func isLogged(_ w: UnloggedWorkout, context: ModelContext) -> Bool {
        let start = w.start
        let sessions = (try? context.fetch(FetchDescriptor<Session>(predicate: #Predicate { $0.endsAt > start }))) ?? []
        return TimeMerge.isLogged(TimeSpan(start: w.start, end: w.end), in: sessions.map { TimeSpan(start: $0.startsAt, end: $0.endsAt) })
    }

    // MARK: - 판정

    private static func judge(_ list: [UnloggedWorkout], context: ModelContext, now: Date) -> [UnloggedWorkout] {
        let from = now.addingTimeInterval(-WorkoutNudge.lookback - 24 * 3600)
        let sessions = ((try? context.fetch(FetchDescriptor<Session>(predicate: #Predicate { $0.endsAt >= from })))  ?? [])
            .map { TimeSpan(start: $0.startsAt, end: $0.endsAt) }
        // 가민에서 하키가 아닌 종목('기타' 등)으로 잰 운동도, 평소 타는 요일·시간과 겹치면 하키로 본다.
        let longAgo = now.addingTimeInterval(-8 * 7 * 24 * 3600)
        let history = ((try? context.fetch(FetchDescriptor<Session>(predicate: #Predicate { $0.startsAt >= longAgo }))) ?? [])
            .map { TimeSpan(start: $0.startsAt, end: $0.endsAt) }
        let slots = RecordReminder.usualSlots(history, now: now)
        let input = list.map { w in
            let span = TimeSpan(start: w.start, end: w.end)
            let hockey = isHockey(w.activityName) || (isOther(w.activityName) && RecordReminder.matchesUsual(span, slots: slots))
            return WorkoutNudge.Workout(id: w.id, span: span, isHockey: hockey)
        }
        // 데일리 기록은 그날 일기를 쓰면 남긴 것으로 본다.
        let journalDays: [Date] = asHockey ? [] : ((try? context.fetch(FetchDescriptor<DailyJournal>(predicate: #Predicate { $0.entryDate >= from }))) ?? []).map(\.entryDate)
        let keep = WorkoutNudge.unlogged(input, sessions: sessions, skipped: ids(skippedKey), now: now, journalDays: journalDays).map(\.id)
        return keep.compactMap { id in list.first { $0.id == id } }
    }

    /// 가민 '아이스하키'는 건강 앱에 하키로, '스케이트'는 스케이팅으로 들어온다.
    static func isHockey(_ name: String) -> Bool { name == "하키" || name == "스케이팅" }
    /// 가민이 종목을 모르면 건강 앱에 '기타'(운동)나 크로스 트레이닝으로 들어온다.
    static func isOther(_ name: String) -> Bool { name == "운동" || name == "크로스 트레이닝" }

    // MARK: - 알림

    /// 켤 때 한 번 권한을 묻는다. 거절하면 false.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    private func post() async {
        var notified = Self.ids(Self.notifiedKey)
        let center = UNUserNotificationCenter.current()
        for w in pending where !notified.contains(w.id) {
            let c = UNMutableNotificationContent()
            if Self.asHockey {
                c.title = "\(w.activityName), 기록할까요?"
                c.body = "\(w.summary) (\(w.source)). 누르면 시간까지 채워서 바로 기록할 수 있어요."
            } else {
                c.title = "\(w.dayWord) 운동, 일기에 남길까요?"
                c.body = "\(w.summary) (\(w.source)). 누르면 그날 일기를 바로 쓸 수 있어요."
            }
            c.sound = .default
            c.userInfo = ["id": w.id, "start": w.start.timeIntervalSince1970, "end": w.end.timeIntervalSince1970,
                          "name": w.activityName, "source": w.source]
            // 못 띄웠으면(알림 꺼짐 등) 알린 것으로 적지 않는다. 다시 켜면 그때 알린다.
            do {
                try await center.add(UNNotificationRequest(identifier: Self.idPrefix + w.id, content: c, trigger: nil))
                notified.insert(w.id)
            } catch {}
        }
        Self.save(notified, Self.notifiedKey)
    }

    fileprivate func open(from info: [AnyHashable: Any]) {
        if let e = info[RecordReminderService.eventKey] as? String, let id = UUID(uuidString: e) {
            openedEventID = id
            return
        }
        if let t = info[RecordReminderService.usualKey] as? Double {
            openedUsualAt = Date(timeIntervalSince1970: t)
            return
        }
        guard let id = info["id"] as? String, let s = info["start"] as? Double, let e = info["end"] as? Double else { return }
        opened = UnloggedWorkout(id: id, start: Date(timeIntervalSince1970: s), end: Date(timeIntervalSince1970: e),
                                 activityName: info["name"] as? String ?? "하키", source: info["source"] as? String ?? "")
    }

    // MARK: - 저장(id만, 최근 200개)

    private static func ids(_ key: String) -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    private static func save(_ s: Set<String>, _ key: String) { UserDefaults.standard.set(Array(s.suffix(200)), forKey: key) }

    // MARK: - 화면 점검용(-demoUnloggedWorkout): 어제 저녁 가민 하키 80분. 건강 앱 없이 카드·기록 흐름을 시험한다.

    private static var demo: Bool { ProcessInfo.processInfo.arguments.contains("-demoUnloggedWorkout") }

    private func demoFiltered(_ container: ModelContainer) -> [UnloggedWorkout] {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date()))!
        let start = cal.date(bySettingHour: 20, minute: 10, second: 0, of: day)!
        let demo = UnloggedWorkout(id: "demo-garmin", start: start, end: start.addingTimeInterval(80 * 60),
                                   activityName: "하키", source: "Garmin Connect")
        return Self.judge([demo], context: container.mainContext, now: Date())
    }
}

/// 아이폰 설정에서 알림을 꺼 두었는지. 앱 안 스위치는 켜진 채로 남으므로 화면이 보일 때·앞으로 올 때 다시 본다.
enum NotificationAuth {
    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// 안내 한 줄을 띄울지. 스위치가 켜져 있는데 거절돼 있으면 띄우고, 다시 허용됐으면 내린다.
    /// 앱 안 권한 창에서 거절해 스위치가 꺼진 경우(이미 떠 있는 안내)는 그대로 둔다.
    static func deniedNote(current: Bool, toggleOn: Bool) async -> Bool {
        let denied = await isDenied()
        if !denied { return false }
        return current || toggleOn
    }
}

/// 알림 권한을 거절해 둔 사람에게 보이는 한 줄. iOS는 한 번 거절하면 다시 묻지 않아 스위치가 그냥 꺼진 채 튕긴다.
struct NotificationDeniedNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("아이폰에서 마하다 알림이 꺼져 있어요.").font(.footnote).foregroundStyle(Theme.danger)
            Button("아이폰 설정에서 켜기") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            }
            .font(.footnote.bold())
        }
    }
}

/// 알림을 눌렀을 때와 앱을 보는 중에 알림이 왔을 때.
final class NudgeNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NudgeNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        await MainActor.run { WorkoutNudgeService.shared.open(from: info) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
