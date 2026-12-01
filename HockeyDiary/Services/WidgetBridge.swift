import Foundation
import SwiftData
import WidgetKit
import HockeyCore

/// 위젯에 보여 줄 숫자를 계산해 공유 키체인에 두고 위젯을 새로 고친다.
/// 앱이 켜질 때, 다시 앞으로 올 때, 기록 시트를 닫을 때 부른다.
enum WidgetBridge {
    static func refresh(_ context: ModelContext, now: Date = Date()) {
        let sessions = (try? context.fetch(FetchDescriptor<Session>())) ?? []
        let drills = (try? context.fetch(FetchDescriptor<DrillLog>())) ?? []
        let checks = (try? context.fetch(FetchDescriptor<BodyCheck>())) ?? []
        let journals = (try? context.fetch(FetchDescriptor<DailyJournal>())) ?? []
        let events = (try? context.fetch(FetchDescriptor<TeamEvent>(sortBy: [SortDescriptor(\.at)]))) ?? []
        let teams = (try? context.fetch(FetchDescriptor<Team>())) ?? []
        let defaults = UserDefaults.standard
        let restJSON = defaults.string(forKey: RestPrefs.key) ?? "[]"
        // 데일리 기록 모드는 빙판 대신 일기 쓴 날을 센다. 하키 기록은 그대로 두고 위젯에만 안 쓴다.
        let mode = UseMode.resolve(raw: defaults.string(forKey: UseMode.key) ?? "", legacyPrestarter: false)
        let counted: [Date] = mode.shows(.hockeyEntries) ? sessions.map(\.startsAt) : journals.map(\.entryDate)

        let cal = Quest.mondayCalendar()
        let week = Quest.week(containing: now)
        var days = Array(repeating: false, count: 7)
        for d in counted where d >= week.start && d < week.end {
            let i = cal.dateComponents([.day], from: cal.startOfDay(for: week.start), to: cal.startOfDay(for: d)).day ?? 0
            if (0..<7).contains(i) { days[i] = true }
        }
        let todayIndex = min(6, max(0, cal.dateComponents([.day], from: cal.startOfDay(for: week.start), to: cal.startOfDay(for: now)).day ?? 0))
        let streak = WeeklyStreak.compute(counted, rests: RestPrefs.ranges(restJSON), now: now)
        let quest = QuestStore.summary(now: now,
                                       facts: QuestStore.facts(sessions: sessions, drills: drills, checks: checks, journals: journals),
                                       level: RecordPrefs.level(), frequency: PlayFrequency.stored(defaults),
                                       targetOverride: defaults.integer(forKey: QuestStore.targetKey))
        let next = events.first { $0.at >= cal.startOfDay(for: now) }
        let nextTitle = next.map { e in e.matchTitle(teamName: teams.first { $0.id == e.teamID }?.name ?? "우리 팀") }

        let snap = WidgetSnapshot(weekDays: days, todayIndex: todayIndex, streakWeeks: streak.current,
                                  monthDone: quest.monthDone, monthTarget: quest.monthTarget, points: quest.points,
                                  resting: RestPrefs.isResting(restJSON),
                                  nextEventTitle: mode.shows(.nextGame) ? nextTitle : nil,
                                  nextEventAt: mode.shows(.nextGame) ? next?.at : nil, updatedAt: now,
                                  dailyHeadline: mode.shows(.hockeyEntries) ? nil : "이번 주 기록")
        SharedStore.save(snap)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
