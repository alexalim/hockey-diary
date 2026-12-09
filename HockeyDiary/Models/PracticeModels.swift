import Foundation
import SwiftData
import HockeyCore

// 연습 드릴 기록과 루틴. 새 모델만 추가한다(기존 저장 구조는 그대로).

/// 드릴 한 번 한 기록.
@Model
final class DrillLog {
    var id: UUID = UUID()
    /// DrillCatalog 키. 직접 만든 드릴은 "custom".
    var drillKey: String = ""
    var title: String = ""
    /// 이어지는 기술 이름(SkillGuide 이름). 직접 만든 드릴은 비울 수 있다.
    var skillName: String = ""
    var unitRaw: String = DrillUnit.reps.rawValue
    var amount: Int = 0
    var at: Date = Date()
    var note: String = ""
    var offIce: Bool = false
    /// 슛 연습한 날의 자신감 1~5(ShotPractice). 나중에 추가, 기본 nil.
    var confidence: Int?

    init(drill: Drill, amount: Int, at: Date = Date()) {
        self.id = UUID()
        self.drillKey = drill.key
        self.title = drill.title
        self.skillName = drill.skillName
        self.unitRaw = drill.unit.rawValue
        self.amount = amount
        self.at = at
        self.offIce = drill.offIce
    }

    init(customTitle: String, skillName: String, unit: DrillUnit, amount: Int, at: Date = Date()) {
        self.id = UUID()
        self.drillKey = "custom"
        self.title = customTitle
        self.skillName = skillName
        self.unitRaw = unit.rawValue
        self.amount = amount
        self.at = at
    }

    var unit: DrillUnit { DrillUnit(rawValue: unitRaw) ?? .reps }
    var amountText: String { "\(amount)\(unit.title)" }

    var entry: DrillStats.Entry? {
        guard !skillName.isEmpty else { return nil }
        return DrillStats.Entry(skillName: skillName, at: at, amount: amount, unit: unit)
    }
}

/// 내가 만든 루틴(드릴 순서와 목표량).
@Model
final class PracticeRoutine {
    var id: UUID = UUID()
    var name: String = ""
    var itemsJSON: String = "[]"
    var createdAt: Date = Date()
    var lastUsedAt: Date?

    init(name: String, items: [RoutineItem]) {
        self.id = UUID()
        self.name = name
        self.itemsJSON = RoutineItem.encode(items)
        self.createdAt = Date()
    }

    var items: [RoutineItem] {
        get { RoutineItem.decode(itemsJSON) }
        set { itemsJSON = RoutineItem.encode(newValue) }
    }
}

enum PracticeStore {
    static func logs(from: Date?, to: Date, context: ModelContext) -> [DrillLog] {
        let all = (try? context.fetch(FetchDescriptor<DrillLog>(sortBy: [SortDescriptor(\.at, order: .reverse)]))) ?? []
        return all.filter { (from == nil || $0.at >= from!) && $0.at <= to }
    }

    /// 기술별 연습량(기간 안).
    static func bySkill(from: Date?, to: Date, context: ModelContext) -> [String: DrillStats.SkillLine] {
        DrillStats.bySkill(logs(from: from, to: to, context: context).compactMap(\.entry))
    }

    /// 템플릿을 내 루틴으로 복사한다. 같은 이름이 이미 있으면 만들지 않고 그 루틴을 돌려준다.
    @discardableResult
    static func importTemplate(_ template: StarterRoutine, context: ModelContext) -> PracticeRoutine {
        let mine = (try? context.fetch(FetchDescriptor<PracticeRoutine>())) ?? []
        // 예전 이름(분 수가 붙어 있던 때)으로 이미 가져온 루틴도 같은 것으로 본다. 두 번 생기지 않게.
        let legacy = ["자유 연습 기본": "자유 연습 30분", "스케이팅 기본기": "스케이팅 기본기 20분"][template.name]
        if let same = mine.first(where: { $0.name == template.name || $0.name == legacy }) { return same }
        let r = PracticeRoutine(name: template.name, items: template.items)
        context.insert(r)
        context.saveOrReport()
        return r
    }

    /// 처음 한 번, 기본 루틴(수업 날 루틴이 맨 앞)을 내 루틴으로 넣어준다.
    /// 목록이 만든 시각순이라 같은 순간에 넣으면 순서가 섞인다. 1초씩 띄워 정한 순서를 지킨다.
    static func seedRoutinesIfNeeded(_ context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<PracticeRoutine>())) ?? 0
        guard count == 0, !UserDefaults.standard.bool(forKey: "routinesSeeded") else { return }
        let base = Date()
        for (i, r) in StarterRoutine.all.enumerated() {
            let p = PracticeRoutine(name: r.name, items: r.items)
            p.createdAt = base.addingTimeInterval(Double(i))
            context.insert(p)
        }
        UserDefaults.standard.set(true, forKey: "routinesSeeded")
        context.saveOrReport()
    }
}

/// 잴 수 있는 목표 하나: "엣지 연습 10분"을 기간(주) 안에 몇 번. 진척은 이 목표를 체크한 기록(Session.goalID)을 센다.
/// 한 번에 하나만 진행한다(closedAt이 nil인 가장 최근 것). 새 목표를 정하면 이전 것을 닫는다.
@Model
final class PracticeGoal {
    var id: UUID = UUID()
    var title: String = ""
    var target: Int = 9
    var startedAt: Date = Date()
    var deadline: Date = Date()
    var closedAt: Date?
    var createdAt: Date = Date()

    init(title: String, target: Int, weeks: Int, start: Date = Date()) {
        self.id = UUID()
        self.title = title
        self.target = target
        self.startedAt = start
        self.deadline = GoalPlan.deadline(start: start, weeks: weeks)
        self.createdAt = Date()
    }
}

enum GoalStore {
    /// 지금 진행 중인 목표(닫지 않은 가장 최근 것).
    static func active(_ goals: [PracticeGoal]) -> PracticeGoal? {
        goals.filter { $0.closedAt == nil }.max { $0.createdAt < $1.createdAt }
    }

    static func progress(_ goal: PracticeGoal, sessions: [Session], now: Date = Date()) -> GoalPlan.Progress {
        GoalPlan.progress(doneDates: sessions.filter { $0.goalID == goal.id }.map(\.startsAt),
                          target: goal.target, start: goal.startedAt, deadline: goal.deadline, now: now)
    }

    /// 새 목표. 진행 중이던 목표는 닫는다.
    @discardableResult
    static func start(title: String, target: Int, weeks: Int, context: ModelContext) -> PracticeGoal {
        let all = (try? context.fetch(FetchDescriptor<PracticeGoal>())) ?? []
        for g in all where g.closedAt == nil { g.closedAt = Date() }
        let g = PracticeGoal(title: title, target: target, weeks: weeks)
        context.insert(g)
        context.saveOrReport()
        return g
    }
}

/// 시간으로 잰 스케이팅 과제 한 번(TimeTrial). 짧을수록 좋다.
@Model
final class TimeTrialRecord {
    var id: UUID = UUID()
    /// TimeTrial rawValue
    var trialKey: String = ""
    var seconds: Double = 0
    var at: Date = Date()
    var note: String = ""

    init(trial: TimeTrial, seconds: Double, at: Date = Date()) {
        self.id = UUID()
        self.trialKey = trial.rawValue
        self.seconds = seconds
        self.at = at
    }

    var record: TimeTrial.Record { .init(seconds: seconds, at: at) }
}

/// 주간·월간 돌아보기 한 번. 건너뛴 것도 남겨 같은 기간을 다시 묻지 않는다.
@Model
final class PeriodReview {
    var id: UUID = UUID()
    /// PeriodReviewRule.Kind rawValue
    var kindRaw: String = PeriodReviewRule.Kind.week.rawValue
    var start: Date = Date()
    var end: Date = Date()
    var text: String = ""
    var skipped: Bool = false
    var createdAt: Date = Date()
    /// 이 돌아보기에 AI가 단 답(다섯 칸, JSON). 비었으면 아직 없음. 다시 열 때 새로 만들지 않게 남긴다.
    var aiReplyJSON: String = ""

    var aiReply: SummaryFacts.Reflection? {
        get { aiReplyJSON.data(using: .utf8).flatMap { try? JSONDecoder().decode(SummaryFacts.Reflection.self, from: $0) } }
        set { aiReplyJSON = newValue.flatMap { try? JSONEncoder().encode($0) }.flatMap { String(data: $0, encoding: .utf8) } ?? "" }
    }

    init(due: PeriodReviewRule.Due, text: String, skipped: Bool) {
        self.id = UUID()
        self.kindRaw = due.kind.rawValue
        self.start = due.start
        self.end = due.end
        self.text = text
        self.skipped = skipped
        self.createdAt = Date()
    }

    var kind: PeriodReviewRule.Kind { PeriodReviewRule.Kind(rawValue: kindRaw) ?? .week }
    var due: PeriodReviewRule.Due { .init(kind: kind, start: start, end: end) }
}
