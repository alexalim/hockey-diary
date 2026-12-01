import Foundation
import SwiftData
import HockeyCore

/// 퀘스트 계산과 달 배지 발급. 값은 기록에서 매번 계산하고, 배지만 EarnedSticker로 남긴다.
enum QuestStore {
    /// 이달 목표 직접 지정(0이면 기본값: 하키 하는 횟수, 없으면 레벨). 직접 정한 목표가 늘 먼저다.
    static let targetKey = "quest.monthlyTarget"

    struct Summary {
        var month: DateInterval
        var monthDone: Int
        var monthTarget: Int
        var points: Int
        var week: DateInterval
        var weekly: [QuestProgress]
        var monthReached: Bool { monthDone >= monthTarget }
    }

    static func facts(sessions: [Session], drills: [DrillLog], checks: [BodyCheck], journals: [DailyJournal]) -> QuestFacts {
        QuestFacts(sessions: sessions.map { .init(date: $0.startsAt, minutes: $0.minutes) },
                   drillDates: drills.map(\.at),
                   conditionDays: checks.map(\.day),
                   journalDates: journals.map(\.entryDate))
    }

    static func monthlyTarget(level: PlayerLevel?, frequency: PlayFrequency?, override: Int) -> Int {
        override > 0 ? override : Quest.monthlyTarget(level: level, frequency: frequency)
    }

    static func summary(now: Date, facts: QuestFacts, level: PlayerLevel?, frequency: PlayFrequency?, targetOverride: Int) -> Summary {
        let m = Quest.month(containing: now)
        return Summary(month: m,
                       monthDone: Quest.monthDone(facts: facts, month: m),
                       monthTarget: monthlyTarget(level: level, frequency: frequency, override: targetOverride),
                       points: Quest.monthPoints(now: now, facts: facts, level: level, frequency: frequency),
                       week: Quest.week(containing: now),
                       weekly: Quest.weeklyProgress(now: now, facts: facts, level: level, frequency: frequency))
    }

    /// 달마다 그 달에 정해 둔 목표(배지 키 → 목표). 지난달을 이달 목표로 다시 재지 않으려고 남긴다.
    static let monthTargetsKey = "quest.monthTargets"
    /// 받았지만 아직 사물함에서 축하를 못 본 배지. 앱을 켤 때 배지를 주므로, 사물함을 열 때 여기서 꺼내 보여 준다.
    static let unseenKey = "quest.unseenBadges"

    /// 이달과 지난달의 목표 달성을 보고 배지를 준다. 이미 받은 건 건너뛴다.
    /// 앱을 켤 때·앞으로 올 때와 퀘스트·사물함 화면에서 부른다. 이달 목표는 부를 때마다 이달 몫으로 적어 둔다.
    @discardableResult
    static func awardBadges(_ context: ModelContext, now: Date = Date(), defaults: UserDefaults = .standard) -> [String] {
        let sessions = (try? context.fetch(FetchDescriptor<Session>())) ?? []
        let facts = QuestFacts(sessions: sessions.map { .init(date: $0.startsAt, minutes: $0.minutes) })
        let target = monthlyTarget(level: RecordPrefs.level(defaults), frequency: PlayFrequency.stored(defaults),
                                   override: defaults.integer(forKey: targetKey))
        var targets = (defaults.dictionary(forKey: monthTargetsKey) as? [String: Int]) ?? [:]
        targets[Quest.badgeKey(month: now)] = target
        defaults.set(targets, forKey: monthTargetsKey)
        let earned = Set(((try? context.fetch(FetchDescriptor<EarnedSticker>())) ?? []).map(\.stickerKey))
        let fresh = Quest.badgesToAward(now: now, facts: facts, currentTarget: target, monthTargets: targets, earned: earned)
        for key in fresh { context.insert(EarnedSticker(stickerKey: key)) }
        if !fresh.isEmpty {
            context.saveOrReport()
            defaults.set((defaults.stringArray(forKey: unseenKey) ?? []) + fresh, forKey: unseenKey)
        }
        return fresh
    }

    /// 아직 축하를 못 본 배지를 꺼내고 비운다.
    static func takeUnseenBadges(defaults: UserDefaults = .standard) -> [String] {
        let keys = defaults.stringArray(forKey: unseenKey) ?? []
        defaults.removeObject(forKey: unseenKey)
        return keys
    }
}
