// 테스트 계층: Integration — 실제 SwiftData 저장소(메모리 모드)에 쓰고 다시 읽는다. Mock 없음.
import XCTest
import SwiftData
import HockeyCore
@testable import HockeyDiary

@MainActor
final class StoreIntegrationTests: XCTestCase {
    var container: ModelContainer!
    var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try AppSchema.container(inMemory: true)
    }

    // T01: 하키가 없는 날 일기 단독 저장·검색·삭제.
    // 돌아보기 '오늘 잘한 것 하나'가 저장되고 다시 읽힌다(나중에 추가한 칸, 기본 빈 값).
    func testWentWellPersists() throws {
        let s = Session(type: .freePractice, startsAt: Date(), minutes: 60)
        context.insert(s)
        XCTAssertEqual(s.wentWell, "", "새 칸은 빈 값으로 시작")
        s.wentWell = "크로스오버 바깥 발이 끝까지 밀렸다"
        try context.save()
        let back = try context.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(back.first?.wentWell, "크로스오버 바깥 발이 끝까지 밀렸다")
    }

    // 연습 뒤 장비 정리 체크(문자열 배열 칸)가 저장되고 다시 읽힌다.
    func testGearCarePersists() throws {
        let s = Session(type: .lesson, startsAt: Date(), minutes: 60)
        context.insert(s)
        XCTAssertEqual(s.gearCare, [])
        s.gearCare = [GearCare.wipeBlades.rawValue, GearCare.dryGear.rawValue]
        try context.save()
        let back = try context.fetch(FetchDescriptor<Session>()).first
        XCTAssertEqual(back?.gearCare, ["wipeBlades", "dryGear"])
        XCTAssertEqual(GearCare.recentText(.wipeBlades, history: [back?.gearCare ?? []]), "최근 1번 중 1번")
    }

    // 슛 연습은 드릴 기록 자리에 종류마다 한 줄. 자신감(나중에 추가한 칸)이 남고 요약에 잡힌다.
    func testShotPracticeLogsAsDrillLogs() throws {
        let log = DrillLog(customTitle: "슛 연습 · 리스트 샷", skillName: "리스트 샷", unit: .reps, amount: 50)
        log.drillKey = ShotPractice.wrist.drillKey
        log.offIce = true
        log.confidence = 4
        context.insert(log)
        try context.save()
        let back = try context.fetch(FetchDescriptor<DrillLog>())
        XCTAssertEqual(back.first?.confidence, 4)
        let s = ShotPractice.summary(back.map { .init(key: $0.drillKey, amount: $0.amount, at: $0.at, confidence: $0.confidence) },
                                     since: Date().addingTimeInterval(-60))
        XCTAssertEqual(s.total, 50)
        XCTAssertEqual(s.confidence, 4)
        XCTAssertNotNil(back.first?.entry, "기술(리스트 샷) 연습량에도 붙는다")
    }

    // 목표는 하나만 진행하고(새로 정하면 이전 것이 닫힌다), 진척은 체크한 기록을 센다 — 기록을 지우면 같이 줄어든다.
    func testGoalProgressCountsCheckedSessions() throws {
        let old = GoalStore.start(title: "슛 50개", target: 3, weeks: 1, context: context)
        let g = GoalStore.start(title: "엣지 연습 10분", target: 9, weeks: 3, context: context)
        XCTAssertNotNil(old.closedAt, "새 목표를 정하면 이전 목표는 닫힌다")
        let goals = try context.fetch(FetchDescriptor<PracticeGoal>())
        XCTAssertEqual(GoalStore.active(goals)?.id, g.id)

        let a = Session(type: .freePractice, startsAt: Date(), minutes: 60); a.goalID = g.id
        let b = Session(type: .lesson, startsAt: Date(), minutes: 60); b.goalID = g.id
        let c = Session(type: .lesson, startsAt: Date(), minutes: 60)
        [a, b, c].forEach(context.insert)
        try context.save()
        var all = try context.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(GoalStore.progress(g, sessions: all).done, 2)

        context.delete(a)
        try context.save()
        all = try context.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(GoalStore.progress(g, sessions: all).done, 1, "기록을 지우면 진척도 줄어든다(따로 센 숫자가 없다)")
    }

    // 시간 재기 기록이 저장되고, 과제별로 모아 최고·변화가 나온다.
    func testTimeTrialRecordsPersistPerTrial() throws {
        let day: TimeInterval = 86_400
        context.insert(TimeTrialRecord(trial: .figure8, seconds: 14.0, at: Date().addingTimeInterval(-14 * day)))
        context.insert(TimeTrialRecord(trial: .figure8, seconds: 12.8, at: Date()))
        context.insert(TimeTrialRecord(trial: .proAgility, seconds: 6.1, at: Date()))
        try context.save()
        let all = try context.fetch(FetchDescriptor<TimeTrialRecord>())
        let f8 = TimeTrial.summary(all.filter { $0.trialKey == TimeTrial.figure8.rawValue }.map(\.record))
        XCTAssertEqual(f8?.best, 12.8)
        XCTAssertEqual(f8?.count, 2)
        XCTAssertEqual(f8.map(TimeTrial.changeText), "처음보다 1.2초 빨라졌어요.")
    }

    // 지난주 기록이 있으면 돌아보기를 묻고, 쓰거나 건너뛰면(저장) 같은 주를 다시 묻지 않는다.
    func testPeriodReviewSavedStopsAsking() throws {
        var cal = Calendar.current
        cal.firstWeekday = 2
        let now = Date()
        let lastWeek = cal.date(byAdding: .day, value: -7, to: now)!
        context.insert(Session(type: .freePractice, startsAt: lastWeek, minutes: 60))
        try context.save()
        let dates = try context.fetch(FetchDescriptor<Session>()).map(\.startsAt)
        // 달이 막 바뀐 주면 월간이 먼저 나올 수 있다. 어느 쪽이든 하나를 저장하면 그 기간은 다시 안 묻는다.
        guard let due = PeriodReviewRule.due(now: now, sessionDates: dates, reviewed: [], calendar: cal) else {
            return XCTFail("지난주 기록이 있는데 돌아보기를 묻지 않는다")
        }
        context.insert(PeriodReview(due: due, text: "엣지가 좋아졌다", skipped: false))
        try context.save()
        let reviewed = try context.fetch(FetchDescriptor<PeriodReview>()).map { (kind: $0.kind, start: $0.start) }
        let again = PeriodReviewRule.due(now: now, sessionDates: dates, reviewed: reviewed, calendar: cal)
        XCTAssertFalse(again?.kind == due.kind && again.map { cal.isDate($0.start, inSameDayAs: due.start) } == true,
                       "돌아본 기간을 또 묻는다")
    }

    // 알림함: 같은 알림은 한 번만 생기고, 읽은 뒤 다시 채워도 되살아나지 않는다. 울린 예약은 알림함으로 옮겨진다.
    func testInboxSyncAddsEachKeyOnceAndKeepsHistory() async throws {
        let end = Date().addingTimeInterval(-3600)
        let w = UnloggedWorkout(id: "w1", start: end.addingTimeInterval(-80 * 60), end: end, activityName: "하키", source: "Garmin Connect")
        await InboxStore.sync(context, pending: [w])
        await InboxStore.sync(context, pending: [w])
        var all = try context.fetch(FetchDescriptor<InboxEntry>())
        XCTAssertEqual(all.filter { $0.key == "workout-w1" }.count, 1, "두 번 채워도 하나")
        XCTAssertEqual(all.first { $0.key == "workout-w1" }?.workout?.source, "Garmin Connect", "다시 열 수 있게 운동 시간·출처를 담는다")

        InboxStore.markAllRead(context)
        await InboxStore.sync(context, pending: [w])
        all = try context.fetch(FetchDescriptor<InboxEntry>())
        XCTAssertEqual(all.filter { $0.readAt == nil }.count, 0, "읽은 알림이 다시 새 알림으로 살아나면 안 된다")

        // 예약해 둔 기록 알림: 울릴 시각이 지나면 알림함으로, 아직이면 계획에 남는다.
        let past = InboxRule.Plan(id: "p1", kind: InboxRule.Kind.recordReminder.rawValue, at: Date().addingTimeInterval(-60),
                                  title: "오늘 하키 했어요?", body: "b")
        let future = InboxRule.Plan(id: "p2", kind: InboxRule.Kind.recordReminder.rawValue, at: Date().addingTimeInterval(3600),
                                    title: "오늘 하키 했어요?", body: "b")
        InboxStore.replacePlans(kind: .recordReminder, with: [past, future], context: context)
        InboxStore.collectFired(context)
        all = try context.fetch(FetchDescriptor<InboxEntry>())
        XCTAssertTrue(all.contains { $0.key == "reminder-p1" }, "울린 예약이 알림함에 없다")
        XCTAssertFalse(all.contains { $0.key == "reminder-p2" }, "아직 안 울린 예약이 알림함에 들어갔다")
        XCTAssertEqual(InboxStore.plans().map(\.id).filter { $0.hasPrefix("p") }, ["p2"])
        InboxStore.replacePlans(kind: .recordReminder, with: [], context: context)   // 다른 시험에 남지 않게
    }

    func testJournalWithoutHockey() throws {
        let j = DailyJournal(entryDate: Date())
        j.body = "업무가 바빴고 연인과 다퉜다."
        j.tags = ["업무", "연애"]
        context.insert(j)
        try context.save()

        let found = try context.fetch(FetchDescriptor<DailyJournal>()).filter { $0.body.contains("업무") }
        XCTAssertEqual(found.count, 1)
        XCTAssertTrue(found[0].isPrivate, "기본 비공개")
        XCTAssertEqual(found[0].tags, ["업무", "연애"])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Session>()), 0)

        context.delete(found[0])
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DailyJournal>()), 0)
    }

    // T02·T03: 수업 기술 3개 → 경기에서 1개 시도, 1개 미시도.
    func testLessonToGameSkillLink() throws {
        DiaryStore.seedIfNeeded(context)
        let skills = try context.fetch(FetchDescriptor<Skill>()).prefix(3).map { $0 }
        let lesson = Session(type: .lesson, startsAt: Date().addingTimeInterval(-86_400))
        context.insert(lesson)
        for s in skills {
            let l = SkillLearning()
            context.insert(l)
            l.skill = s
            l.session = lesson
        }
        let game = Session(type: .miniGame, startsAt: Date())
        context.insert(game)
        let tried = SkillAttempt(), untried = SkillAttempt()
        context.insert(tried); context.insert(untried)
        tried.skill = skills[0]; tried.tried = true; tried.outcome = .partial
        untried.skill = skills[1]; untried.tried = false
        tried.session = game; untried.session = game
        try context.save()

        XCTAssertEqual(skills[0].stats.lessonCount, 1)
        XCTAssertEqual(skills[0].stats.triedEvents, 1)
        XCTAssertEqual(skills[1].stats.untriedEvents, 1)
        XCTAssertNil(skills[1].stats.successRate, "미시도는 실패율에 안 들어감")
        XCTAssertEqual(skills[2].stats.triedEvents + skills[2].stats.untriedEvents, 0)

        let recommended = DiaryStore.recommendedSkills(before: game.startsAt, context: context)
        XCTAssertEqual(Set(recommended.map(\.id)), Set(skills.map(\.id)))
    }

    // T14·T11: 러너 교체 이력 보존과 연마 이후 시간 누적.
    func testRunnerSwapAndSharpeningMinutes() throws {
        let skate = Skate(brand: "Bauer", model: "Vapor")
        let a = RunnerSet(name: "A"), b = RunnerSet(name: "B")
        context.insert(skate); context.insert(a); context.insert(b)
        let t0 = Date().addingTimeInterval(-86_400 * 10)
        XCTAssertNil(DiaryStore.install(a, on: skate, at: t0, context: context))
        XCTAssertEqual(skate.currentRunner?.id, a.id)

        let s1 = Session(type: .lesson, startsAt: t0.addingTimeInterval(86_400), minutes: 60)
        context.insert(s1)
        DiaryStore.setUsage(for: s1, skate: skate, runner: a, iceMinutes: 50, context: context)
        let sharp = SharpeningLog(hollow: "5/8", at: t0.addingTimeInterval(86_400 * 2))
        context.insert(sharp); sharp.runner = a
        let s2 = Session(type: .miniGame, startsAt: t0.addingTimeInterval(86_400 * 3), minutes: 90)
        context.insert(s2)
        DiaryStore.setUsage(for: s2, skate: skate, runner: a, iceMinutes: 40, context: context)
        DiaryStore.setUsage(for: s2, skate: skate, runner: a, iceMinutes: 45, context: context) // 수정해도 1건
        try context.save()
        XCTAssertEqual(s2.usages.count, 1)
        XCTAssertEqual(DiaryStore.minutesSinceSharpening(a, context: context), 45)

        XCTAssertNil(DiaryStore.install(b, on: skate, at: t0.addingTimeInterval(86_400 * 4), context: context))
        XCTAssertEqual(skate.currentRunner?.id, b.id)
        XCTAssertEqual(a.installations.count, 1)
        XCTAssertNotNil(a.installations[0].removedAt, "A의 장착 기간이 닫혀 이력으로 남음")
    }

    // ICE-01·ICE-03: 활동 종류와 빙판 유형은 별개, 빙판 유형을 바꿔도 장비 기록은 그대로.
    func testSurfaceChangeKeepsUsage() throws {
        let skate = Skate(brand: "CCM", model: "Jetspeed")
        context.insert(skate)
        let s = Session(type: .regularGame)
        s.surface = .outdoorRink
        context.insert(s)
        DiaryStore.setUsage(for: s, skate: skate, runner: nil, iceMinutes: 70, context: context)
        try context.save()
        s.surface = .pond
        try context.save()
        XCTAssertEqual(s.type, .regularGame)
        XCTAssertEqual(s.surfaceRaw, "POND")
        XCTAssertEqual(s.usages.count, 1)
        XCTAssertEqual(s.usages.first?.iceMinutes, 70)
    }

    // T18: 스티커 4개 배치·회전 후 다시 열어도 위치·크기·각도·앞뒤 순서가 그대로.
    func testStickerPlacementsPersist() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("t18-\(UUID().uuidString).store")
        let schema = Schema(AppSchema.models)
        do {
            let c = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
            let ctx = ModelContext(c)
            for i in 0..<4 {
                let p = StickerPlacement(stickerKey: "star", x: 0.1 * Double(i + 1), y: 0.2, zIndex: i)
                ctx.insert(p)
                p.placement = Placement(x: p.x, y: 0.2 + 0.1 * Double(i), scale: 1.5, rotation: 30 * Double(i), z: 3 - i)
            }
            try ctx.save()
        }
        let c2 = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
        let back = try ModelContext(c2).fetch(FetchDescriptor<StickerPlacement>()).sorted { $0.x < $1.x }
        XCTAssertEqual(back.count, 4)
        for (i, p) in back.enumerated() {
            XCTAssertEqual(p.x, 0.1 * Double(i + 1), accuracy: 1e-9)
            XCTAssertEqual(p.y, 0.2 + 0.1 * Double(i), accuracy: 1e-9)
            XCTAssertEqual(p.scale, 1.5)
            XCTAssertEqual(p.rotation, 30 * Double(i), accuracy: 1e-9)
            XCTAssertEqual(p.zIndex, 3 - i)
        }
    }

    // T19·T17: 락커 테마·번호를 바꿔도 장비·연마 원본은 그대로, 번호 007 유지.
    func testLockerThemeDoesNotTouchEquipment() throws {
        let skate = Skate(brand: "Bauer", model: "Vapor")
        let runner = RunnerSet(name: "A")
        context.insert(skate); context.insert(runner)
        let log = SharpeningLog(hollow: "5/8")
        context.insert(log); log.runner = runner
        try context.save()
        let profile = LockerStore.profile(context)
        profile.numberText = LockerNumber.normalize("007")
        profile.theme = .neonPink
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<LockerProfile>()).first?.numberText, "007")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Skate>()), 1)
        XCTAssertEqual(runner.sharpenings.first?.hollow, "5/8")
        XCTAssertEqual(skate.name, "Bauer Vapor")
    }

    // LK-13: 성취 스티커는 기록 기준으로 한 번만 발급.
    func testMilestoneStickersAwardedOnce() throws {
        context.insert(Session(type: .lesson))
        try context.save()
        XCTAssertEqual(LockerStore.awardMilestones(context), ["first-lesson"])
        XCTAssertEqual(LockerStore.awardMilestones(context), [])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<EarnedSticker>()), 1)
    }

    // P2 워치: 같은 전달이 두 번 와도 활동은 한 건만, 기분·시간 보존.
    func testWatchWorkoutImportedOnce() throws {
        let t0 = Date().addingTimeInterval(-7200)
        let p = WatchWorkoutPayload(type: .regularGame, start: t0, end: t0.addingTimeInterval(5400), moodBefore: 2, moodAfter: 4)
        WatchBridge.importWorkout(p, context: context)
        WatchBridge.importWorkout(p, context: context)
        let all = try context.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].id, p.id)
        XCTAssertEqual(all[0].minutes, 90)
        XCTAssertEqual(all[0].type, .regularGame)
        XCTAssertEqual(all[0].moodAfter, 4)

        // 쉬프트·얼음 위 시간·거리·빙판 유형도 들어온다.
        let q = WatchWorkoutPayload(type: .freePractice, start: t0, end: t0.addingTimeInterval(3600), shifts: 8, onIceSeconds: 930, distanceMeters: 2100, surface: .pond)
        WatchBridge.importWorkout(q, context: context)
        let pond = try XCTUnwrap(context.fetch(FetchDescriptor<Session>()).first { $0.id == q.id })
        XCTAssertEqual(pond.surface, .pond)
        XCTAssertEqual(pond.shifts, 8)
        XCTAssertEqual(pond.onIceMinutes, 16, "930초 → 반올림 16분")
        XCTAssertEqual(pond.distanceMeters, 2100)
    }

    func testHealthSavedWatchWorkoutAfterNudgeRecordIsNotDuplicated() throws {
        // 테스트 계층: Integration — 건강 앱이 먼저 와 '기록할까요?'로 남긴 운동에 워치 전달이 늦게 와도 기록은 한 건, 워치 값은 빈 칸에만 채운다.
        let t0 = Date().addingTimeInterval(-7200)
        let nudged = Session(type: .regularGame, startsAt: t0.addingTimeInterval(60), minutes: 88)
        nudged.moodAfter = 3
        context.insert(nudged)
        try context.save()
        let p = WatchWorkoutPayload(type: .regularGame, start: t0, end: t0.addingTimeInterval(5400), moodBefore: 2, moodAfter: 5,
                                    savedToHealth: true, shifts: 11, onIceSeconds: 1500)
        WatchBridge.importWorkout(p, context: context)
        let all = try context.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(all.count, 1, "같은 운동이 두 건이 됐다")
        XCTAssertEqual(all[0].id, nudged.id)
        XCTAssertEqual(all[0].shifts, 11)
        XCTAssertEqual(all[0].onIceMinutes, 25)
        XCTAssertEqual(all[0].moodBefore, 2, "빈 칸은 워치 값으로 채운다")
        XCTAssertEqual(all[0].moodAfter, 3, "사용자가 적은 값은 덮지 않는다")
    }

    func testTappingOldNudgeFindsTheSavedSession() throws {
        // 테스트 계층: Integration — 이미 기록한 운동의 알림을 다시 눌렀을 때 저장소에서 그 기록을 찾는다(빌드 157 제보: 같은 수업 두 건).
        let t0 = Date().addingTimeInterval(-86_400)
        let w = UnloggedWorkout(id: "w", start: t0, end: t0.addingTimeInterval(109 * 60), activityName: "하키", source: "Garmin Connect")
        XCTAssertFalse(WorkoutNudgeService.isLogged(w, context: context))
        context.insert(Session(type: .lesson, startsAt: t0, minutes: 109))
        try context.save()
        XCTAssertTrue(WorkoutNudgeService.isLogged(w, context: context))
    }

    func testKeepingOneDuplicateMovesPhotoJournalAndEvent() throws {
        // 테스트 계층: Integration — 같은 시간 기록 둘 중 하나를 남기면, 지우는 쪽의 사진·일기·팀 일정은 남긴 기록으로 옮겨 온다.
        let t0 = Date().addingTimeInterval(-86_400)
        let keep = Session(type: .lesson, startsAt: t0, minutes: 109), extra = Session(type: .lesson, startsAt: t0, minutes: 109)
        context.insert(keep); context.insert(extra)
        keep.learnedToday = "남길 메모"
        let photo = PhotoAsset(imageData: Data([1])); context.insert(photo); photo.session = extra
        let j = DailyJournal(entryDate: t0); j.linkedSessionID = extra.id; context.insert(j)
        let e = TeamEvent(teamID: UUID(), at: t0); e.sessionID = extra.id; context.insert(e)
        try context.save()
        DiaryStore.keepOne(keep, removing: extra, context: context)
        let left = try context.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(left.map(\.learnedToday), ["남길 메모"])
        XCTAssertEqual(left[0].photos.count, 1, "지우는 쪽의 사진이 사라졌다")
        XCTAssertEqual(try context.fetch(FetchDescriptor<PhotoAsset>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DailyJournal>())[0].linkedSessionID, keep.id)
        XCTAssertEqual(try context.fetch(FetchDescriptor<TeamEvent>())[0].sessionID, keep.id)
    }

    func testDeletingSessionClearsJournalLink() throws {
        // 테스트 계층: Integration — 활동을 지우면 그 활동과 이어 둔 일기는 남고 연결만 풀린다.
        let s = Session(type: .lesson)
        context.insert(s)
        let j = DailyJournal(entryDate: s.startsAt)
        j.body = "오늘 수업 재밌었다"
        j.linkedSessionID = s.id
        context.insert(j)
        try context.save()
        DiaryStore.deleteSession(s, context: context)
        let journals = try context.fetch(FetchDescriptor<DailyJournal>())
        XCTAssertEqual(journals.count, 1, "일기는 남아야 한다")
        XCTAssertNil(journals[0].linkedSessionID, "지운 활동을 가리키는 연결이 남았다")
    }

    func testMonthBadgeUsesThatMonthsTargetAndWaitsForLocker() throws {
        // 테스트 계층: Integration — 달 배지는 그 달에 적어 둔 목표로 재고, 사물함을 열 때 못 본 배지로 한 번 꺼내진다.
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "quest-badge-test"))
        defaults.removePersistentDomain(forName: "quest-badge-test")
        defer { defaults.removePersistentDomain(forName: "quest-badge-test") }
        let cal = Calendar.current
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!
        let nov = cal.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 10))!
        for day in 0..<5 { context.insert(Session(type: .lesson, startsAt: nov.addingTimeInterval(Double(day) * 86_400))) }
        try context.save()
        // 11월엔 목표 4였고, 12월에 목표를 8로 올렸다.
        defaults.set([Quest.badgeKey(month: nov): 4], forKey: QuestStore.monthTargetsKey)
        defaults.set(8, forKey: QuestStore.targetKey)
        XCTAssertEqual(QuestStore.awardBadges(context, now: now, defaults: defaults), [Quest.badgeKey(month: nov)])
        XCTAssertEqual(QuestStore.awardBadges(context, now: now, defaults: defaults), [], "같은 배지를 두 번 주지 않는다")
        XCTAssertEqual((defaults.dictionary(forKey: QuestStore.monthTargetsKey) as? [String: Int])?[Quest.badgeKey(month: now)], 8, "이달 목표를 적어 둔다")
        XCTAssertEqual(QuestStore.takeUnseenBadges(defaults: defaults), [Quest.badgeKey(month: nov)])
        XCTAssertEqual(QuestStore.takeUnseenBadges(defaults: defaults), [], "한 번 보여 주면 비운다")
    }

    func testPlayFrequencySetsDefaultTargetButOverrideWins() throws {
        // 테스트 계층: Integration — '한 달에 1번쯤'을 고르면 이달 목표 기본값이 1회가 되어 한 번 타면 배지.
        // 직접 정한 목표가 있으면 그게 먼저이고, 지난달에 적어 둔 목표는 바뀌지 않는다.
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "quest-frequency-test"))
        defaults.removePersistentDomain(forName: "quest-frequency-test")
        defer { defaults.removePersistentDomain(forName: "quest-frequency-test") }
        let cal = Calendar.current
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10))!
        let nov = cal.date(from: DateComponents(year: 2026, month: 11, day: 5, hour: 10))!
        context.insert(Session(type: .lesson, startsAt: now.addingTimeInterval(-86_400)))
        try context.save()
        defaults.set([Quest.badgeKey(month: nov): 4], forKey: QuestStore.monthTargetsKey)
        defaults.set(PlayerLevel.seasoned.rawValue, forKey: RecordPrefs.levelKey)
        defaults.set(PlayFrequency.monthlyOnce.rawValue, forKey: PlayFrequency.key)

        XCTAssertEqual(QuestStore.awardBadges(context, now: now, defaults: defaults), [Quest.badgeKey(month: now)],
                       "고급이라도 한 달 1번 탄다고 했으면 1회가 목표")
        var targets = defaults.dictionary(forKey: QuestStore.monthTargetsKey) as? [String: Int]
        XCTAssertEqual(targets?[Quest.badgeKey(month: now)], 1)
        XCTAssertEqual(targets?[Quest.badgeKey(month: nov)], 4, "지난달 목표는 그대로")

        defaults.set(5, forKey: QuestStore.targetKey)
        QuestStore.awardBadges(context, now: now, defaults: defaults)
        targets = defaults.dictionary(forKey: QuestStore.monthTargetsKey) as? [String: Int]
        XCTAssertEqual(targets?[Quest.badgeKey(month: now)], 5, "직접 정한 목표가 기본값보다 먼저")
    }

    // 슛 차트: 활동별로 저장·교체되고, 활동을 지우면 같이 지워진다.
    func testShotsFollowSession() throws {
        let game = Session(type: .miniGame)
        context.insert(game)
        let other = Session(type: .miniGame)
        context.insert(other)
        try context.save()
        DiaryStore.replaceShots(for: game.id, with: [ShotPoint(x: 0.5, y: 0.3, outcome: .goal), ShotPoint(x: 0.2, y: 0.4, outcome: .saved)], context: context)
        DiaryStore.replaceShots(for: other.id, with: [ShotPoint(x: 0.5, y: 0.8, outcome: .missed)], context: context)
        try context.save()
        XCTAssertEqual(DiaryStore.shots(for: game.id, context: context).count, 2)
        XCTAssertEqual(ShotStats.compute(DiaryStore.shots(for: game.id, context: context).map(\.point)).goals, 1)

        DiaryStore.replaceShots(for: game.id, with: [ShotPoint(x: 0.5, y: 0.3, outcome: .blocked)], context: context)
        try context.save()
        XCTAssertEqual(DiaryStore.shots(for: game.id, context: context).map(\.point.outcome), [.blocked], "초안대로 교체")
        XCTAssertEqual(DiaryStore.shots(for: other.id, context: context).count, 1, "다른 활동 슛은 그대로")

        DiaryStore.deleteShots(for: game.id, context: context)
        context.delete(game)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ShotMark>()), 1)
    }

    // 골리 모드: 세이브·실점이 보존되고 세이브율이 맞다.
    func testGoalieFields() throws {
        let game = Session(type: .regularGame)
        context.insert(game)
        game.playedGoalie = true; game.saves = 27; game.goalsAgainst = 3
        try context.save()
        let back = try XCTUnwrap(context.fetch(FetchDescriptor<Session>()).first)
        XCTAssertEqual(back.goalieStats?.savePctText, "90.0%")
        XCTAssertNil(Session(type: .lesson).goalieStats)
    }

    // 연습: 루틴 저장·왕복, 드릴 기록이 기술별로 묶인다.
    func testRoutineAndDrillLogs() throws {
        // 테스트 호스트 앱이 뜨면서 연습 탭이 실제 저장소에 먼저 시드하고 플래그를 켠다. 메모리 저장소엔 다시 시드되게 플래그를 지운다.
        UserDefaults.standard.removeObject(forKey: "routinesSeeded")
        PracticeStore.seedRoutinesIfNeeded(context)
        let routines = try context.fetch(FetchDescriptor<PracticeRoutine>(sortBy: [SortDescriptor(\.createdAt)]))
        // 테스트 계층: Integration — 내 루틴은 만든 시각순으로 보인다. 같은 순간에 넣으면 순서가 섞여 수업 날 루틴이 맨 앞에 안 올 수 있었다.
        XCTAssertEqual(routines.map(\.name), StarterRoutine.all.map(\.name), "기본 루틴이 정한 순서대로(수업 날 루틴 맨 앞)")
        let r = PracticeRoutine(name: "내 루틴", items: [RoutineItem(drillKey: "stop-lines", target: 12)])
        context.insert(r)
        try context.save()
        XCTAssertEqual(r.items.first?.target, 12)

        let d = try XCTUnwrap(DrillCatalog.drill("stickhandle-8"))
        context.insert(DrillLog(drill: d, amount: 3))
        context.insert(DrillLog(drill: d, amount: 2))
        context.insert(DrillLog(customTitle: "내 드릴", skillName: "", unit: .reps, amount: 10))
        try context.save()
        let by = PracticeStore.bySkill(from: nil, to: Date().addingTimeInterval(60), context: context)
        XCTAssertEqual(by["퍽 드리블"]?.minutes, 5)
        XCTAssertEqual(by["퍽 드리블"]?.sessions, 2)
        XCTAssertNil(by[""], "기술 없는 드릴은 기술별 집계에서 빠짐")
    }

    // 팀: 명단·일정·참석·라인업 저장, 일정으로 경기 기록 만들기는 한 번만.
    func testTeamEventAndSession() throws {
        let team = Team(name: "펭귄스"); context.insert(team)
        let a = TeamMember(teamID: team.id, name: "민수"), b = TeamMember(teamID: team.id, name: "지훈")
        context.insert(a); context.insert(b)
        let ev = TeamEvent(teamID: team.id, at: Date().addingTimeInterval(86_400)); ev.opponent = "베어스"; ev.rinkName = "목동"
        context.insert(ev)
        var att = AttendanceSheet(); att[a.id] = .going; ev.attendance = att
        var lu = Lineup(); lu.assign(a.id, to: .c1); ev.lineup = lu
        try context.save()
        XCTAssertEqual(TeamStore.members(of: team, context: context).count, 2)
        XCTAssertEqual(ev.attendance.count(.going, among: [a.id, b.id]), 1)
        XCTAssertEqual(ev.lineup[.c1], a.id)
        let s1 = TeamStore.makeSession(for: ev, context: context)
        let s2 = TeamStore.makeSession(for: ev, context: context)
        XCTAssertEqual(s1.id, s2.id, "두 번 눌러도 기록은 하나")
        XCTAssertEqual(s1.opponent, "베어스"); XCTAssertEqual(s1.rinkName, "목동"); XCTAssertEqual(s1.type, .regularGame)
    }

    // 일정으로 만든 기록을 지우면 일정은 '기록 없음'으로 돌아가고, 슛도 같이 지워진다. 다른 일정의 연결은 그대로.
    func testDeletingSessionFreesTeamEvent() throws {
        let team = Team(name: "펭귄스"); context.insert(team)
        let ev = TeamEvent(teamID: team.id, at: Date().addingTimeInterval(-3_600)); ev.opponent = "베어스"
        let other = TeamEvent(teamID: team.id, at: Date().addingTimeInterval(-90_000))
        context.insert(ev); context.insert(other)
        let s = TeamStore.makeSession(for: ev, context: context)
        let kept = TeamStore.makeSession(for: other, context: context)
        DiaryStore.replaceShots(for: s.id, with: [ShotPoint(x: 0.5, y: 0.3, outcome: .goal)], context: context)
        try context.save()
        XCTAssertEqual(ev.sessionID, s.id)

        DiaryStore.deleteSession(s, context: context)

        XCTAssertNil(ev.sessionID, "지운 기록을 가리키는 연결이 남으면 '기록 보기'가 빈 기록을 새로 만든다")
        XCTAssertEqual(other.sessionID, kept.id, "다른 일정의 연결은 그대로")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Session>()).map(\.id), [kept.id])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ShotMark>()), 0)
    }

    // 팀을 지우면 그 팀의 명단(뺀 사람 포함)과 일정만 지워진다. 다른 팀과, 일정으로 만든 기록은 남는다.
    func testDeletingTeamRemovesOnlyItsMembersAndEvents() throws {
        let a = Team(name: "펭귄스"), b = Team(name: "베어스"); context.insert(a); context.insert(b)
        let gone = TeamMember(teamID: a.id, name: "김하키"), left = TeamMember(teamID: a.id, name: "뺀 사람"); left.isActive = false
        let stays = TeamMember(teamID: b.id, name: "박수비")
        [gone, left, stays].forEach(context.insert)
        let evA = TeamEvent(teamID: a.id, at: Date().addingTimeInterval(3_600)), evB = TeamEvent(teamID: b.id, at: Date().addingTimeInterval(7_200))
        context.insert(evA); context.insert(evB)
        let record = TeamStore.makeSession(for: evA, context: context)
        try context.save()

        TeamStore.deleteTeam(a, context: context)

        XCTAssertEqual(TeamStore.teams(context).map(\.name), ["베어스"])
        XCTAssertEqual(try context.fetch(FetchDescriptor<TeamMember>()).map(\.name), ["박수비"])
        XCTAssertEqual(try context.fetch(FetchDescriptor<TeamEvent>()).map(\.id), [evB.id])
        XCTAssertEqual(try context.fetch(FetchDescriptor<Session>()).map(\.id), [record.id], "일정으로 만든 기록은 내 기록이라 남는다")
    }

    // 루틴 템플릿을 가져오면 내 루틴으로 복사된다. 같은 이름을 두 번 가져와도 하나만 있다.
    func testImportingRoutineTemplateCopiesOnce() throws {
        let t = StarterRoutine.templates.last!
        let first = PracticeStore.importTemplate(t, context: context)
        let again = PracticeStore.importTemplate(t, context: context)
        XCTAssertEqual(first.id, again.id)
        let mine = try context.fetch(FetchDescriptor<PracticeRoutine>())
        XCTAssertEqual(mine.map(\.name), [t.name])
        XCTAssertEqual(mine[0].items, t.items)
    }

    // 기록에서 템플릿을 만들면 종류·시간·장소만 담긴다. 이름을 비우면 '종류 · 링크장'.
    func testRecordTemplateFromSession() throws {
        let s = Session(type: .lesson, startsAt: Date().addingTimeInterval(-7_200), minutes: 50)
        s.rinkName = "목동"; s.surface = .indoorRink; s.coachNotes = "비밀 메모"
        context.insert(s); try context.save()

        let named = RecordTemplateStore.make(from: s, name: " 화요일 수업 ", context: context)
        let unnamed = RecordTemplateStore.make(from: s, name: "  ", context: context)

        XCTAssertEqual(named.name, "화요일 수업")
        XCTAssertEqual(unnamed.name, "수업 · 목동")
        XCTAssertEqual(named.type, .lesson); XCTAssertEqual(named.minutes, 50)
        XCTAssertEqual(named.rinkName, "목동"); XCTAssertEqual(named.surface, .indoorRink)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RecordTemplate>()), 2)
    }
    // T17: 뺀 링크장은 다음 기록 저장(touch)으로 되살아나지 않는다. 직접 다시 담으면(upsert) 돌아온다.
    func testRemovedRinkStaysRemoved() throws {
        UserDefaults.standard.removeObject(forKey: RinkStore.removedKey)
        let r = RinkStore.upsert(name: "목동", address: "", lat: nil, lon: nil, context: context)
        try context.save()
        RinkStore.remove(r, context: context)
        try context.save()
        RinkStore.touch(name: "목동", context: context)   // 직전 기록에서 미리 채워진 이름으로 저장
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Rink>()), 0, "뺀 링크장이 기록 저장으로 되살아났다")
        RinkStore.upsert(name: "목동", address: "", lat: nil, lon: nil, context: context)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Rink>()), 1, "직접 다시 담은 링크장이 안 생겼다")
        RinkStore.touch(name: "목동", context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Rink>()), 1)
        UserDefaults.standard.removeObject(forKey: RinkStore.removedKey)
    }

    // 챙김 알림: 저장된 팀 일정 두 시간 전에 하루 한 번. 이미 기록과 이어진 일정은 뺀다.
    func testCareReminderReadsStoredEvents() throws {
        let cal = Calendar.current
        let now = cal.date(bySettingHour: 10, minute: 0, second: 0, of: Date())!
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!
        let evening = cal.date(bySettingHour: 20, minute: 0, second: 0, of: tomorrow)!
        let team = Team(name: "챙김 시험")
        context.insert(team)
        let event = TeamEvent(teamID: team.id, at: evening)
        context.insert(event)
        try context.save()
        XCTAssertEqual(CareReminderService.fires(context, now: now), [CareNudge.Fire(at: evening.addingTimeInterval(-2 * 3600), planned: true)])
        event.sessionID = UUID()
        try context.save()
        XCTAssertTrue(CareReminderService.fires(context, now: now).isEmpty, "이미 기록한 일정에 먹고 가라고 했다")
    }

    // T18: 위젯 숫자는 앱이 저장한 시점 기준이다. 주가 바뀌면 지난주 체크를 비우고, 오늘 칸과 지난 일정을 맞춘다.
    func testWidgetSnapshotAgesWithTime() {
        var cal = Calendar(identifier: .gregorian); cal.firstWeekday = 2
        let sunday = cal.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 20))!   // 일요일
        let snap = WidgetSnapshot(weekDays: [true, false, true, false, false, false, true], todayIndex: 6,
                                  streakWeeks: 3, monthDone: 4, monthTarget: 6, points: 20, resting: false,
                                  nextEventTitle: "일요일 경기", nextEventAt: sunday, updatedAt: sunday)
        let monday = cal.date(byAdding: .hour, value: 5, to: sunday)!                              // 월요일 새벽 1시
        let aged = snap.aged(to: monday)
        XCTAssertEqual(aged.weekDays, Array(repeating: false, count: 7), "새 주인데 지난주 체크가 남았다")
        XCTAssertEqual(aged.todayIndex, 0, "월요일인데 오늘 칸이 일요일에 남았다")
        XCTAssertNil(aged.nextEventTitle, "지난 일정이 다음 경기로 남았다")
        let sameDay = snap.aged(to: cal.date(byAdding: .hour, value: 1, to: sunday)!)
        XCTAssertEqual(sameDay.weekDays, snap.weekDays, "같은 주 안에서는 체크가 그대로여야 한다")
        XCTAssertEqual(sameDay.todayIndex, 6)
    }
}

