import Foundation

/// '뭐할까' 탭: 지금 하면 좋은 것을 기록에서 골라 순서대로 내놓는다.
/// 규칙은 전부 여기 있고 화면은 보여 주기만 한다. 같은 사실이면 언제나 같은 답이 나온다.
public enum WhatNow {
    public enum Kind: String, Sendable {
        case rest, logEvent, prepareEvent, bodyCheck, quest, drill, routine, goal, sharpen, journal, firstIce, learn, gear
    }

    public struct Suggestion: Equatable, Identifiable, Sendable {
        public let kind: Kind
        public let title: String
        public let detail: String
        /// 버튼 글. 비어 있으면 버튼 없이 카드 안에서 바로 한다(몸 상태처럼).
        public let action: String
        /// 보조 값: 드릴 키, 퀘스트 종류, 일정 제목.
        public let key: String
        public var id: String { kind.rawValue + ":" + key }

        public init(kind: Kind, title: String, detail: String, action: String, key: String = "") {
            self.kind = kind; self.title = title; self.detail = detail; self.action = action; self.key = key
        }
    }

    public struct DrillFact: Equatable, Sendable {
        public var skillName: String
        public var at: Date
        public init(skillName: String, at: Date) { self.skillName = skillName; self.at = at }
    }

    /// 내 루틴 하나(이름과 걸리는 시간).
    public struct RoutineFact: Equatable, Sendable {
        public var name: String
        public var minutes: Int
        public init(name: String, minutes: Int) { self.name = name; self.minutes = minutes }
    }

    public struct Facts: Sendable {
        public var now: Date
        public var resting: Bool
        public var events: [HomePrompt.Event]
        /// 몸 상태 기능이 켜져 있고 오늘 아직 안 남겼는지 따로 본다.
        public var conditionOn: Bool
        public var bodyCheckedToday: Bool
        public var journaledToday: Bool
        public var quests: [QuestProgress]
        public var drills: [DrillFact]
        public var lastGoal: String?
        public var lastSessionAt: Date?
        public var sharpenDue: Bool
        public var hasTeam: Bool
        /// 오늘 남긴 몸 상태(1 처짐 ~ 5 최고). 안 남겼으면 nil.
        public var bodyToday: Int? = nil
        /// 지금 쓸 수 있는 시간(분). 고르지 않았으면 nil.
        public var minutesFree: Int? = nil
        public var routines: [RoutineFact] = []
        /// 아직 얼음에 서 본 적 없는 사람(입문 전). 몸 상태·퀘스트 대신 흥미를 붙일 것부터 권한다.
        public var prestarter: Bool = false
        /// 어젯밤 평소보다 1시간 넘게 덜 잤는지(ConditionTrack.sleptShort). 오늘 몸 상태를 남겼으면 그 답이 우선.
        public var shortSleepToday: Bool = false
        /// 사는 곳 날씨·미세먼지로 본 나가기 좋은지. 지역을 안 골랐거나 모르면 nil.
        public var outside: Outdoor.Outlook? = nil

        public init(now: Date, resting: Bool = false, events: [HomePrompt.Event] = [], conditionOn: Bool = true,
                    bodyCheckedToday: Bool = false, journaledToday: Bool = false, quests: [QuestProgress] = [],
                    drills: [DrillFact] = [], lastGoal: String? = nil, lastSessionAt: Date? = nil,
                    sharpenDue: Bool = false, hasTeam: Bool = false) {
            self.now = now; self.resting = resting; self.events = events; self.conditionOn = conditionOn
            self.bodyCheckedToday = bodyCheckedToday; self.journaledToday = journaledToday; self.quests = quests
            self.drills = drills; self.lastGoal = lastGoal; self.lastSessionAt = lastSessionAt
            self.sharpenDue = sharpenDue; self.hasTeam = hasTeam
        }
    }

    /// 한 화면에 보여 줄 최대 개수. 많으면 고르기가 일이 된다.
    public static let maxCount = 5
    /// 드릴을 고를 때 돌아보는 기간.
    public static let drillWindowDays = 14
    /// 이만큼 빙판을 안 탔으면 '첫 빙판' 카드를 낸다.
    public static let idleDays = 7
    /// 이만큼 안 탔으면 빙판 드릴 대신 지상 운동을 권한다.
    public static let groundDays = 3
    /// 일정이 이만큼 남았을 때부터 먹고 가라고 말한다.
    static let eatHours = 3.0

    public static func suggest(_ f: Facts, calendar: Calendar = .current) -> [Suggestion] {
        if f.resting {
            return [Suggestion(kind: .rest, title: "쉬는 중이에요", detail: "연속 기록과 목표는 멈춰 있어요. 돌아오면 이어서 세어 드려요.", action: "쉬는 중 끝내기")]
        }
        // 입문 전이고 기록이 없으면: 집 드릴 → 하키 구경 → 링크장 → 장비. 몸 상태·퀘스트는 아직 뜻이 없다.
        if f.prestarter && f.lastSessionAt == nil {
            let first = pickDrill([], now: f.now, calendar: calendar)
            return [
                Suggestion(kind: .drill, title: "드릴 하나: \(first.title)", detail: "얼음 없이 집에서 바로 할 수 있어요. \(first.targetText())부터요.",
                           action: "지금 시작", key: first.key),
                Suggestion(kind: .learn, title: "하키 구경하기", detail: FirstIce.Step.watch.detail, action: FirstIce.Step.watch.action),
                Suggestion(kind: .firstIce, title: "링크장 한 번 가 보기", detail: FirstIce.Step.rink.detail, action: "링크장 찾기"),
                Suggestion(kind: .gear, title: "장비 알아보기", detail: FirstIce.Step.gear.detail, action: FirstIce.Step.gear.action),
            ]
        }
        var out: [Suggestion] = []
        let hour = calendar.component(.hour, from: f.now)
        let today = calendar.startOfDay(for: f.now)

        // 1. 방금 끝난 팀 일정인데 기록이 없다.
        let todays = f.events.filter { calendar.isDate($0.start, inSameDayAs: f.now) }
        if let e = todays.filter({ !$0.logged }).first(where: {
            let end = $0.start.addingTimeInterval(Double($0.minutes) * 60)
            return end <= f.now && f.now.timeIntervalSince(end) <= 6 * 3600
        }) {
            out.append(Suggestion(kind: .logEvent, title: "\(e.title) 끝났죠? 바로 남겨요",
                                  detail: "시간과 장소는 팀 일정에서 가져와 미리 채워 둘게요.", action: "기록하기", key: e.title))
        }

        // 2. 오늘 뒤에 있거나 사흘 안에 오는 일정.
        if let e = todays.filter({ $0.start > f.now }).min(by: { $0.start < $1.start }) {
            out.append(Suggestion(kind: .prepareEvent, title: "오늘 \(timeText(e.start, calendar)) \(e.title)",
                                  detail: e.start.timeIntervalSince(f.now) <= eatHours * 3600
                                      ? "가볍게 뭐 좀 먹고 물도 챙겨요. 지난번 목표도 한 번 떠올려 봐요."
                                      : "몸 상태 한 번 보고, 지난번 목표를 떠올려요.", action: "팀 일정 보기", key: e.title))
        } else if let e = f.events.filter({ $0.start > f.now && !calendar.isDate($0.start, inSameDayAs: f.now) })
            .min(by: { $0.start < $1.start }),
            let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: e.start)).day, days <= 3 {
            out.append(Suggestion(kind: .prepareEvent, title: "D-\(days) \(e.title)",
                                  detail: "전술 한 번 보고 장비도 점검해 둬요.", action: "팀 일정 보기", key: e.title))
        }

        // 3. 오늘 몸 상태.
        if f.conditionOn && !f.bodyCheckedToday {
            out.append(Suggestion(kind: .bodyCheck, title: "오늘 몸 상태 남기기",
                                  detail: "1초면 돼요. 쌓이면 경기 전 컨디션이 보여요.", action: ""))
        }

        // 4. 드릴 하나(이번 주 드릴 퀘스트도 이걸로 채운다).
        let drill = pickDrill(f.drills, now: f.now, calendar: calendar)
        let drillDetail: String
        if f.drills.isEmpty {
            drillDetail = "처음이라 집에서 할 수 있는 걸로 골랐어요. \(drill.targetText())부터요."
        } else if isNight(hour) {
            drillDetail = "늦은 시간이라 집에서 하는 걸로 골랐어요. \(drill.targetText())이면 돼요."
        } else {
            drillDetail = "최근 \(drillWindowDays)일 \(drill.skillName) 연습이 제일 적었어요. \(drill.targetText())만 해 봐요."
        }
        var drillCard = Suggestion(kind: .drill, title: "드릴 하나: \(drill.title)", detail: drillDetail, action: "지금 시작", key: drill.key)
        // 몸이 무거운 날, 또는 몸 상태를 안 남겼는데 어젯밤 잠이 짧았던 날. 직접 남긴 몸 상태가 잠 기록보다 우선한다.
        let lightReason: String? = {
            if let body = f.bodyToday { return body <= lowBody ? "몸이 무거운 날이에요." : nil }
            return f.shortSleepToday ? "어젯밤 평소보다 1시간 넘게 덜 잤어요." : nil
        }()
        if let reason = lightReason, let light = DrillCatalog.drill(lightDrillKey) {
            // 가장 가벼운 집 드릴 하나만. 쉬어도 된다고 먼저 말한다.
            drillCard = Suggestion(kind: .drill, title: "오늘은 가볍게: \(light.title)",
                                   detail: "\(reason) 쉬어도 돼요. 하고 싶으면 \(light.targetText())만요.", action: "지금 시작", key: light.key)
        } else if let free = f.minutesFree, free >= routineMinMinutes,
                  let r = f.routines.filter({ $0.minutes > 0 && $0.minutes <= free }).max(by: { $0.minutes < $1.minutes }) {
            drillCard = Suggestion(kind: .routine, title: "루틴: \(r.name)",
                                   detail: "\(free)분이면 이 루틴이 딱 맞아요. 약 \(r.minutes)분 걸려요.", action: "지금 시작", key: r.name)
        } else if let ground = groundCard(f, hasEventLater: todays.contains { $0.start > f.now }, calendar: calendar) {
            drillCard = ground
        } else if let free = f.minutesFree {
            let fit = fits(drill, in: free) ? drill : (DrillCatalog.all.first { $0.offIce == drill.offIce && fits($0, in: free) } ?? drill)
            drillCard = Suggestion(kind: .drill, title: "드릴 하나: \(fit.title)",
                                   detail: "\(free)분 안에 끝나요. \(fit.targetText())만 하면 돼요.", action: "지금 시작", key: fit.key)
        }

        // 5. 이번 주 퀘스트 중 가장 가까운 것. 다른 카드가 이미 덮는 종류는 뺀다.
        var covered: Set<QuestKind> = [.drills]
        if out.contains(where: { $0.kind == .bodyCheck }) { covered.insert(.conditions) }
        let journalCard = hour >= 20 && !f.journaledToday
        if journalCard { covered.insert(.journals) }
        if let q = f.quests.filter({ !$0.isDone && !covered.contains($0.quest.kind) })
            .min(by: { ($0.quest.target - $0.done) < ($1.quest.target - $1.done) }) {
            let left = q.quest.target - q.done
            out.append(Suggestion(kind: .quest, title: "이번 주 퀘스트: \(q.quest.title)",
                                  detail: "\(q.done)/\(q.quest.target)\(q.quest.unit) 했어요. \(left)\(q.quest.unit) 남았어요.",
                                  action: questAction(q.quest.kind), key: q.quest.kind.rawValue))
        }
        out.append(drillCard)

        // 6. 지난 수업의 다음 목표.
        if let g = f.lastGoal?.trimmingCharacters(in: .whitespacesAndNewlines), !g.isEmpty {
            out.append(Suggestion(kind: .goal, title: "지난 목표 이어서", detail: g, action: "훈련 보기"))
        }

        // 7. 연마.
        if f.sharpenDue {
            out.append(Suggestion(kind: .sharpen, title: "날 갈 때 됐나 볼까요?",
                                  detail: "정해 둔 만큼 탔어요. 엣지가 밀리지 않으면 더 타도 돼요.", action: "락커 보기"))
        }

        // 8. 저녁 일기.
        if journalCard {
            out.append(Suggestion(kind: .journal, title: "오늘 어땠어요?", detail: "한 줄이면 돼요. 내일의 나한테 남기는 거예요.", action: "일기 쓰기"))
        }

        // 9. 빙판을 오래 안 탔다.
        let idle: Bool
        if let last = f.lastSessionAt {
            idle = (calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: today).day ?? 0) >= idleDays
        } else {
            idle = true
        }
        if idle {
            out.append(Suggestion(kind: .firstIce, title: "다음엔 언제 타요?",
                                  detail: f.hasTeam ? "팀 일정을 넣어 두면 전날 알려 드려요." : "링크장 자유 스케이팅 시간이라도 하나 잡아 봐요.",
                                  action: f.hasTeam ? "팀 일정 넣기" : "링크장 찾기"))
        }

        return Array(out.prefix(maxCount))
    }

    /// 최근 2주 안에 가장 덜 한 기술의 드릴. 기록이 없으면 집에서 하는 첫 드릴, 밤이면 집 드릴만 고른다.
    public static func pickDrill(_ drills: [DrillFact], now: Date, calendar: Calendar = .current) -> Drill {
        let night = isNight(calendar.component(.hour, from: now))
        guard !drills.isEmpty, let first = DrillCatalog.offIce.first else {
            return DrillCatalog.offIce.first ?? DrillCatalog.all[0]
        }
        let pool = night ? DrillCatalog.offIce : DrillCatalog.onIce
        let since = calendar.date(byAdding: .day, value: -drillWindowDays, to: now) ?? now
        var counts: [String: Int] = [:]
        for d in drills where d.at >= since { counts[d.skillName, default: 0] += 1 }
        let skills = pool.map(\.skillName)
        let least = skills.min { (counts[$0] ?? 0, skills.firstIndex(of: $0) ?? 0) < (counts[$1] ?? 0, skills.firstIndex(of: $1) ?? 0) }
        return pool.first { $0.skillName == least } ?? first
    }

    /// 오늘 일정이 없을 때 링크에 가야 하는 드릴 대신 내는 지상 운동 카드.
    /// 며칠 얼음을 쉬었으면 늘, 하루 이틀이면 나가기 좋은 날에만. 오늘 이미 탔으면 내지 않는다.
    static func groundCard(_ f: Facts, hasEventLater: Bool, calendar: Calendar) -> Suggestion? {
        guard let last = f.lastSessionAt, !hasEventLater else { return nil }
        let off = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: f.now)).day ?? 0
        guard off >= 1 else { return nil }
        let g = pickGround(f.drills, now: f.now, minutesFree: f.minutesFree, outside: f.outside, calendar: calendar)
        let detail: String
        if case .goOut(let reason)? = f.outside, g.outdoor {
            detail = "\(reason) 나가서 \(g.targetText())만 해 볼까요?"
        } else if off < groundDays {
            return nil
        } else if case .stayIn(let reason)? = f.outside {
            detail = "\(reason) 오늘은 집에서 \(g.targetText())만 해 볼까요?"
        } else {
            detail = "며칠 얼음을 쉬었네요. \(g.outdoor ? "잠깐 나가서" : "집에서") \(g.targetText())만 해 볼까요?"
        }
        return Suggestion(kind: .drill, title: "오늘은 지상 운동: \(g.title)", detail: detail, action: "지금 시작", key: g.key)
    }

    /// 지상 운동 하나. 최근 2주 안에 가장 덜 한 것 중에서 날마다 돌아가며 고른다(같은 날은 같은 답). 밤이나 나가기 나쁜 날엔 집에서 하는 것만,
    /// 나가기 좋은 날엔 밖에서 하는 것부터.
    public static func pickGround(_ drills: [DrillFact], now: Date, minutesFree: Int? = nil, outside: Outdoor.Outlook? = nil, calendar: Calendar = .current) -> Drill {
        let night = isNight(calendar.component(.hour, from: now))
        var home = night, goOut = false
        switch outside {
        case .stayIn?: home = true
        case .goOut?: goOut = !night
        case nil: break
        }
        var pool = DrillCatalog.careDrills.filter { d in !(home && d.outdoor) && (minutesFree.map { fits(d, in: $0) } ?? true) }
        if goOut, pool.contains(where: \.outdoor) { pool = pool.filter(\.outdoor) }
        let since = calendar.date(byAdding: .day, value: -drillWindowDays, to: now) ?? now
        func count(_ d: Drill) -> Int { drills.filter { $0.skillName == d.skillName && $0.at >= since }.count }
        let least = pool.map(count).min() ?? 0
        let ties = pool.filter { count($0) == least }
        guard !ties.isEmpty else { return DrillCatalog.offIce.first ?? DrillCatalog.all[0] }
        return ties[(calendar.ordinality(of: .day, in: .era, for: now) ?? 0) % ties.count]
    }

    static func isNight(_ hour: Int) -> Bool { hour >= 21 || hour < 6 }

    /// 몸 상태가 이 값 이하면 '가볍게' 카드를 낸다(1 처짐, 2 약간).
    public static let lowBody = 2
    static let lightDrillKey = "office-balance"
    /// 이만큼은 시간이 있어야 루틴을 권한다. 그보다 짧으면 드릴 하나.
    public static let routineMinMinutes = 10

    static func fits(_ d: Drill, in minutes: Int) -> Bool {
        StarterRoutine.estimatedMinutes([RoutineItem(drillKey: d.key, target: d.defaultTarget)]) <= minutes
    }

    static func questAction(_ k: QuestKind) -> String {
        switch k {
        case .sessions: return "기록하기"
        case .drills: return "드릴 시작"
        case .conditions: return "몸 상태 남기기"
        case .journals: return "일기 쓰기"
        case .minutes: return "훈련 보기"
        }
    }

    static func timeText(_ d: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}
