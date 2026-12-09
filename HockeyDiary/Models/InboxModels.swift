import Foundation
import SwiftData
import HockeyCore

/// 알림함 한 줄. 키(InboxRule)로 한 번만 생기고, 읽어도 남는다(이력).
@Model
final class InboxEntry {
    var id: UUID = UUID()
    /// InboxRule 키. 같은 키는 다시 만들지 않는다.
    var key: String = ""
    var kindRaw: String = InboxRule.Kind.workout.rawValue
    var title: String = ""
    var body: String = ""
    var at: Date = Date()
    var readAt: Date?

    // 누르면 열 것. 운동은 알림함에 남는 동안(건강 앱 3일 창이 지나도) 다시 열 수 있게 시간까지 담는다.
    var workoutID: String?
    var workoutStart: Date?
    var workoutEnd: Date?
    var workoutName: String = ""
    var workoutSource: String = ""
    var eventID: String?
    var reviewKindRaw: String?
    var reviewStart: Date?
    var reviewEnd: Date?

    init(key: String, kind: InboxRule.Kind, title: String, body: String, at: Date) {
        self.id = UUID()
        self.key = key
        self.kindRaw = kind.rawValue
        self.title = title
        self.body = body
        self.at = at
    }

    var kind: InboxRule.Kind { InboxRule.Kind(rawValue: kindRaw) ?? .workout }

    var workout: UnloggedWorkout? {
        guard let id = workoutID, let s = workoutStart, let e = workoutEnd else { return nil }
        return UnloggedWorkout(id: id, start: s, end: e, activityName: workoutName, source: workoutSource)
    }

    var reviewDue: PeriodReviewRule.Due? {
        guard let k = reviewKindRaw.flatMap(PeriodReviewRule.Kind.init(rawValue:)), let s = reviewStart, let e = reviewEnd else { return nil }
        return .init(kind: k, start: s, end: e)
    }
}

/// 알림함 채우기. 앱이 앞으로 올 때마다 앱 상태에서 새 알림을 찾아 넣는다(이미 있는 키는 건너뛴다).
@MainActor
enum InboxStore {
    private static let plansKey = "inbox.plans"

    // MARK: - 예약 알림 계획(울린 뒤 알림함으로 옮긴다)

    static func plans(_ d: UserDefaults = .standard) -> [InboxRule.Plan] {
        (d.data(forKey: plansKey)).flatMap { try? JSONDecoder().decode([InboxRule.Plan].self, from: $0) } ?? []
    }

    private static func savePlans(_ p: [InboxRule.Plan], _ d: UserDefaults = .standard) {
        d.set(try? JSONEncoder().encode(p), forKey: plansKey)
    }

    /// 이 종류의 예약을 새로 짠 것으로 바꾼다. 바꾸기 전에 이미 울린 것은 알림함으로 옮긴다(지우면 이력이 사라진다).
    static func replacePlans(kind: InboxRule.Kind, with new: [InboxRule.Plan], context: ModelContext, now: Date = Date()) {
        collectFired(context, now: now)
        savePlans(plans().filter { $0.kind != kind.rawValue } + new)
    }

    /// 울릴 시각이 지난 예약을 알림함에 넣고 계획에서 뺀다.
    static func collectFired(_ context: ModelContext, now: Date = Date()) {
        let all = plans()
        let fired = InboxRule.fired(all, now: now)
        guard !fired.isEmpty else { return }
        var have = keys(context)
        for p in fired {
            let key = InboxRule.reminderKey(p.id)
            guard !have.contains(key) else { continue }
            let e = InboxEntry(key: key, kind: InboxRule.Kind(rawValue: p.kind) ?? .recordReminder, title: p.title, body: p.body, at: p.at)
            e.eventID = p.eventID
            context.insert(e)
            have.insert(key)
        }
        savePlans(all.filter { p in !fired.contains { $0.id == p.id } })
        context.saveOrReport()
    }

    // MARK: - 앱 상태에서 찾기

    private static func keys(_ context: ModelContext) -> Set<String> {
        Set(((try? context.fetch(FetchDescriptor<InboxEntry>())) ?? []).map(\.key))
    }

    /// 앱이 앞으로 올 때 부른다. pending: 기록 안 한 운동(WorkoutNudgeService).
    static func sync(_ context: ModelContext, pending: [UnloggedWorkout], now: Date = Date()) async {
        collectFired(context, now: now)
        var have = keys(context)
        func add(_ key: String, _ kind: InboxRule.Kind, _ title: String, _ body: String, at: Date, fill: (InboxEntry) -> Void = { _ in }) {
            guard !have.contains(key) else { return }
            let e = InboxEntry(key: key, kind: kind, title: title, body: body, at: at)
            fill(e)
            context.insert(e)
            have.insert(key)
        }

        // 화면 점검용(-demoUsualReminder): 평소 타는 날 기록 알림(일정 없음)이 한 시간 전에 울린 것처럼.
        if ProcessInfo.processInfo.arguments.contains("-demoUsualReminder") {
            add(InboxRule.reminderKey("record-usual-demo"), .recordReminder, "오늘 하키 했어요?",
                "가민을 썼다면 Garmin Connect를 한 번 열어 주세요.", at: now.addingTimeInterval(-3600))
        }

        // 1) 기록 안 한 운동
        for w in pending {
            add(InboxRule.workoutKey(w.id), .workout, "\(w.activityName), 기록할까요?",
                "\(w.summary)\(w.source.isEmpty ? "" : " · \(w.source)")", at: w.end) { e in
                e.workoutID = w.id; e.workoutStart = w.start; e.workoutEnd = w.end
                e.workoutName = w.activityName; e.workoutSource = w.source
            }
        }

        let sessions = (try? context.fetch(FetchDescriptor<Session>())) ?? []

        // 2) 돌아보기
        let reviews = (try? context.fetch(FetchDescriptor<PeriodReview>())) ?? []
        if let due = PeriodReviewRule.due(now: now, sessionDates: sessions.map(\.startsAt),
                                          reviewed: reviews.map { (kind: $0.kind, start: $0.start) }) {
            add(InboxRule.reviewKey(kind: due.kind.rawValue, start: due.start), .review,
                "\(PeriodReviewRule.title(due)) 돌아보기", "그 기간 기록을 보고 한 줄 남겨요.", at: due.end) { e in
                e.reviewKindRaw = due.kind.rawValue; e.reviewStart = due.start; e.reviewEnd = due.end
            }
        }

        // 3) 목표
        let goals = (try? context.fetch(FetchDescriptor<PracticeGoal>())) ?? []
        if let g = GoalStore.active(goals) {
            let p = GoalStore.progress(g, sessions: sessions, now: now)
            for kind in InboxRule.goalKinds(p) {
                if kind == .goalDone {
                    add(InboxRule.goalKey(g.id.uuidString, done: true), .goalDone, "'\(g.title)' 목표를 채웠어요", GoalPlan.text(p), at: now)
                } else {
                    add(InboxRule.goalKey(g.id.uuidString, done: false), .goalDue, "'\(g.title)' 목표 마감이 다가와요",
                        GoalPlan.text(p) + " · " + GoalPlan.hint(p), at: now)
                }
            }
        }

        // 4) 배지
        let badges = ((try? context.fetch(FetchDescriptor<EarnedSticker>())) ?? []).filter { $0.stickerKey.hasPrefix("badge-") }
        for b in badges {
            add(InboxRule.badgeKey(b.stickerKey), .badge, "배지를 받았어요",
                "\(StickerCatalog.def(b.stickerKey)?.title ?? "이달 목표 배지") · 락커 문에 붙일 수 있어요.", at: b.earnedAt)
        }

        // 5) 가민·건강 연결 점검(한 번만)
        let d = UserDefaults.standard
        let healthOn = d.bool(forKey: HealthPrefs.enabledKey) && HealthService.shared.isAvailable
        if healthOn, !have.contains(InboxRule.healthCheckKey) {
            let from = now.addingTimeInterval(-14 * 24 * 3600)
            let recent = sessions.filter { $0.startsAt >= from }.count
            if recent > 0, let read = try? await HealthService.shared.workouts(from: from, to: now),
               InboxRule.healthCheckDue(healthOn: healthOn, workoutsRead14d: read.count, sessions14d: recent) {
                add(InboxRule.healthCheckKey, .healthCheck, "건강 앱에서 운동이 안 보여요",
                    "최근 2주 기록은 있는데 건강 앱 운동이 하나도 안 읽혀요. 가민이면 ① Garmin Connect › 연결된 앱 › Apple 건강에서 운동 켜기 ② 아이폰 설정 › 건강 › 데이터 접근 › 마하다에서 운동 읽기 켜기 ③ 운동 뒤 Garmin Connect 한 번 열기를 확인해 주세요.",
                    at: now)
            }
        }
        context.saveOrReport()
    }

    static func markAllRead(_ context: ModelContext, now: Date = Date()) {
        for e in (try? context.fetch(FetchDescriptor<InboxEntry>(predicate: #Predicate { $0.readAt == nil }))) ?? [] { e.readAt = now }
        context.saveOrReport()
    }
}
