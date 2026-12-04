import Foundation
import SwiftData
import HockeyCore

// SwiftData 모델. enum은 String rawValue로 저장하고, 계산·집계는 HockeyCore 순수 함수에 맡긴다.
// 관계는 항상 context.insert 뒤에 연결한다(삽입 전 연결은 iOS 17에서 불안정).
// #Predicate 안에서는 enum·옵셔널 체인을 쓰지 않고, 가져온 뒤 메모리에서 거른다.

/// 수업·미니게임·정규게임·자유 연습 공통 활동 (Session).
/// 활동 종류(typeRaw)와 빙판 유형(surfaceRaw)은 독립 필드다 (ICE-01).
@Model
final class Session {
    var id: UUID = UUID()
    var typeRaw: String = ActivityType.lesson.rawValue
    var startsAt: Date = Date()
    var endsAt: Date = Date()

    // 장소·환경 (S15)
    var surfaceRaw: String = SurfaceType.unknown.rawValue
    var rinkName: String = ""
    var iceFeelRaw: String?
    var weatherMemo: String = ""

    // 기분·컨디션. 입력하지 않아도 저장된다 (FR-06).
    var moodBefore: Int?
    var moodAfter: Int?
    var fatigue: Int?
    var learnedToday: String = ""
    /// 오늘 잘한 것 하나(돌아보기). 나중에 추가, 기본 빈 값.
    var wentWell: String = ""
    /// 연습 끝나고 한 장비 정리(GearCare rawValue). 나중에 추가, 기본 빈 배열.
    var gearCare: [String] = []
    /// 이 기록에서 한 목표(PracticeGoal.id). 목표 진척은 이 칸을 센다. 나중에 추가, 기본 nil.
    var goalID: UUID?

    // 수업 (LessonLog)
    var coachNotes: String = ""
    var selfRating: Int?
    var nextGoal: String = ""

    // 경기 (GameLog). 전부 선택 항목 (FR-02).
    var opponent: String = ""
    var scoreFor: Int?
    var scoreAgainst: Int?
    var position: String = ""
    var goals: Int?
    var assists: Int?
    var review: String = ""
    // 정규게임 선택 스탯(나중에 추가, 기본 nil). 골리로 뛴 날은 세이브·실점.
    var plusMinus: Int?
    var penaltyMinutes: Int?
    var shifts: Int?
    /// 워치로 잰 얼음 위 시간(분)과 야외·폰드 GPS 총거리(m). 나중에 추가, 기본 nil.
    var onIceMinutes: Int?
    var distanceMeters: Double?
    var playedGoalie: Bool = false
    /// 처음 얼음에 선 날(입문 '처음 탄 날 남기기'로 쓴 기록). 나중에 추가, 기본 false.
    var isFirstIce: Bool = false
    var saves: Int?
    var goalsAgainst: Int?

    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \SkillLearning.session) var learnings: [SkillLearning] = []
    @Relationship(deleteRule: .cascade, inverse: \SkillAttempt.session) var attempts: [SkillAttempt] = []
    @Relationship(deleteRule: .cascade, inverse: \EquipmentUsage.session) var usages: [EquipmentUsage] = []
    @Relationship(deleteRule: .nullify, inverse: \PhotoAsset.session) var photos: [PhotoAsset] = []

    init(type: ActivityType, startsAt: Date = Date(), minutes: Int = 60) {
        self.id = UUID()
        self.typeRaw = type.rawValue
        self.startsAt = startsAt
        self.endsAt = startsAt.addingTimeInterval(Double(minutes) * 60)
        self.createdAt = Date()
    }

    var type: ActivityType {
        get { ActivityType(rawValue: typeRaw) ?? .lesson }
        set { typeRaw = newValue.rawValue }
    }

    var surface: SurfaceType {
        get { SurfaceType(rawValue: surfaceRaw) ?? .unknown }
        set { surfaceRaw = newValue.rawValue }
    }

    var iceFeel: IceFeel? {
        get { iceFeelRaw.flatMap(IceFeel.init(rawValue:)) }
        set { iceFeelRaw = newValue?.rawValue }
    }

    var minutes: Int { max(0, Int(endsAt.timeIntervalSince(startsAt) / 60)) }

    var title: String {
        if isFirstIce { return "처음 탄 날" }
        if type.isGame, !opponent.isEmpty { return "\(type.title) · vs \(opponent)" }
        return type.title
    }

    var sample: ActivitySample {
        ActivitySample(sessionID: id, at: startsAt, type: type, surface: surface, minutes: minutes,
                       moodBefore: moodBefore, moodAfter: moodAfter)
    }
}

/// 재사용 가능한 기술 사전.
@Model
final class Skill {
    var id: UUID = UUID()
    var name: String = ""
    var category: String = ""
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \SkillLearning.skill) var learnings: [SkillLearning] = []
    @Relationship(deleteRule: .cascade, inverse: \SkillAttempt.skill) var attempts: [SkillAttempt] = []

    init(name: String, category: String) {
        self.id = UUID()
        self.name = name
        self.category = category
        self.createdAt = Date()
    }

    var stats: SkillStats {
        SkillStats.compute(
            lessonSessionIDs: learnings.compactMap { $0.session?.id },
            attempts: attempts.compactMap { a in
                guard let sid = a.session?.id else { return nil }
                return AttemptRecord(sessionID: sid, tried: a.tried, outcome: a.outcome, count: a.count)
            })
    }
}

/// 수업에서 배운 기술 (수업 N:M 기술).
@Model
final class SkillLearning {
    var id: UUID = UUID()
    var session: Session?
    var skill: Skill?
    var feedback: String = ""
    /// 체감 난도 1~5
    var difficulty: Int?
    var goal: String = ""

    init() {
        self.id = UUID()
    }
}

/// 경기에서 기술을 적용한 기록. tried=false는 미시도 (FR-03).
@Model
final class SkillAttempt {
    var id: UUID = UUID()
    var session: Session?
    var skill: Skill?
    var tried: Bool = false
    var outcomeRaw: String?
    var count: Int?
    var notes: String = ""

    init() {
        self.id = UUID()
    }

    var outcome: AttemptOutcome? {
        get { outcomeRaw.flatMap(AttemptOutcome.init(rawValue:)) }
        set { outcomeRaw = newValue?.rawValue }
    }
}

/// 하루 한 번 남기는 '오늘 몸 상태' 1~5. 하키 안 탄 날도 남긴다(컨디션 흐름용). 새 모델만 추가.
@Model
final class BodyCheck {
    var id: UUID = UUID()
    var day: Date = Date()
    var value: Int = 3
    var createdAt: Date = Date()

    init(day: Date, value: Int) {
        self.id = UUID()
        self.day = Calendar.current.startOfDay(for: day)
        self.value = value
        self.createdAt = Date()
    }
}

/// 하루 일기. 하키 없는 날도 만들 수 있고 기본 비공개다 (FR-05).
@Model
final class DailyJournal {
    var id: UUID = UUID()
    var entryDate: Date = Date()
    var mood: Int?
    var tagsRaw: String = ""
    var body: String = ""
    var isPrivate: Bool = true
    var linkedSessionID: UUID?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \PhotoAsset.journal) var photos: [PhotoAsset] = []

    init(entryDate: Date = Date()) {
        self.id = UUID()
        self.entryDate = entryDate
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var tags: [String] {
        get { JournalTag.parse(tagsRaw) }
        set { tagsRaw = JournalTag.join(newValue) }
    }
}

/// 앱 안에 복사해 둔 사진. 항목을 지워도 사진 앱의 원본은 건드리지 않는다 (FR-08).
@Model
final class PhotoAsset {
    var id: UUID = UUID()
    @Attribute(.externalStorage) var imageData: Data = Data()
    var createdAt: Date = Date()
    var session: Session?
    var journal: DailyJournal?

    init(imageData: Data) {
        self.id = UUID()
        self.imageData = imageData
        self.createdAt = Date()
    }
}

/// 스케이트(부츠). 삭제 대신 사용 종료로 이력을 남긴다 (EQ-01·EQ-02).
@Model
final class Skate {
    var id: UUID = UUID()
    var brand: String = ""
    var model: String = ""
    var size: String = ""
    var fit: String = ""
    var statusRaw: String = SkateStatus.main.rawValue
    var isPrimary: Bool = false
    var purchasedAt: Date?
    var memo: String = ""
    @Attribute(.externalStorage) var coverPhoto: Data?
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \RunnerInstallation.skate) var installations: [RunnerInstallation] = []

    init(brand: String, model: String) {
        self.id = UUID()
        self.brand = brand
        self.model = model
        self.createdAt = Date()
    }

    var status: SkateStatus {
        get { SkateStatus(rawValue: statusRaw) ?? .main }
        set { statusRaw = newValue.rawValue }
    }

    var name: String {
        let n = [brand, model].filter { !$0.isEmpty }.joined(separator: " ")
        return n.isEmpty ? "이름 없는 스케이트" : n
    }

    /// 지금 장착된 러너.
    var currentRunner: RunnerSet? {
        installations.first { $0.removedAt == nil }?.runner
    }
}

/// 러너(날) 세트. 부츠와 따로 관리하고 연마 이력을 독립으로 가진다 (EQ-03).
@Model
final class RunnerSet {
    var id: UUID = UUID()
    var name: String = ""
    var model: String = ""
    var currentHollow: String?
    /// 사용자가 정한 점검 기준(분). 없으면 알림 없음.
    var checkThresholdMinutes: Int?
    /// 횟수로 정한 점검 기준(번). 시간 기준과 둘 중 하나만 쓴다. 나중에 추가된 값이라 기본 nil.
    var checkThresholdSessions: Int?
    /// 날 교체 알림 기준: 연마 횟수 또는 사용 개월. 나중에 추가된 값이라 기본 nil.
    var replaceAfterSharpenings: Int?
    var replaceAfterMonths: Int?
    /// 날을 바꿔서 그만 쓴 날. 기록은 남긴다.
    var retiredAt: Date?
    var memo: String = ""
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \RunnerInstallation.runner) var installations: [RunnerInstallation] = []
    @Relationship(deleteRule: .cascade, inverse: \SharpeningLog.runner) var sharpenings: [SharpeningLog] = []

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
    }

    var lastSharpening: SharpeningLog? { sharpenings.max { $0.at < $1.at } }

    /// 처음 쓴 날: 첫 장착일, 없으면 등록일.
    var firstUsedAt: Date { installations.map(\.installedAt).min() ?? createdAt }

    var needsReplacement: Bool {
        retiredAt == nil && RunnerLife.needsReplacement(
            sharpenings: sharpenings.count, monthsUsed: RunnerLife.monthsUsed(since: firstUsedAt),
            afterSharpenings: replaceAfterSharpenings, afterMonths: replaceAfterMonths)
    }

    var lifeSummary: String {
        let months = RunnerLife.monthsUsed(since: firstUsedAt)
        let used = months == 0 ? "쓴 지 한 달 안 됐어요" : "쓴 지 \(months)개월"
        return "연마 \(sharpenings.count)번 · \(used)"
    }

    var installedSkate: Skate? { installations.first { $0.removedAt == nil }?.skate }
}

/// 러너 장착 이력. removedAt이 nil이면 지금 장착 중.
@Model
final class RunnerInstallation {
    var id: UUID = UUID()
    var runner: RunnerSet?
    var skate: Skate?
    var installedAt: Date = Date()
    var removedAt: Date?

    /// 관계(runner·skate)는 context.insert 뒤에 연결한다.
    init(at: Date) {
        self.id = UUID()
        self.installedAt = at
    }

    var span: InstallSpan? {
        guard let r = runner?.id, let s = skate?.id else { return nil }
        return InstallSpan(runnerID: r, skateID: s, from: installedAt, to: removedAt)
    }
}

/// 연마 기록. 원본 연마값은 바꾸지 않는다.
@Model
final class SharpeningLog {
    var id: UUID = UUID()
    var runner: RunnerSet?
    var at: Date = Date()
    var hollow: String = ""
    var shop: String = ""
    var grip: Int?
    var glide: Int?
    var stop: Int?
    var turn: Int?
    var memo: String = ""

    init(hollow: String, at: Date = Date()) {
        self.id = UUID()
        self.hollow = hollow
        self.at = at
    }
}

/// 활동에서 실제 쓴 장비와 얼음 위 시간 (EQ-05). 활동 1건에 1개.
@Model
final class EquipmentUsage {
    var id: UUID = UUID()
    var session: Session?
    var skateID: UUID?
    var runnerID: UUID?
    var iceMinutes: Int = 0

    init(skateID: UUID?, runnerID: UUID?, iceMinutes: Int) {
        self.id = UUID()
        self.skateID = skateID
        self.runnerID = runnerID
        self.iceMinutes = iceMinutes
    }

    var record: UsageRecord? {
        guard let s = session else { return nil }
        return UsageRecord(sessionID: s.id, at: s.startsAt, skateID: skateID, runnerID: runnerID, iceMinutes: iceMinutes)
    }
}

/// 슛 표시 하나. Session과 관계 대신 sessionID로 묶어서 기존 Session 구조를 건드리지 않는다.
@Model
final class ShotMark {
    var id: UUID = UUID()
    var sessionID: UUID = UUID()
    var x: Double = 0.5
    var y: Double = 0.5
    var outcomeRaw: String = ShotOutcome.saved.rawValue
    var createdAt: Date = Date()

    init(sessionID: UUID, point: ShotPoint) {
        self.id = UUID()
        self.sessionID = sessionID
        self.x = point.x
        self.y = point.y
        self.outcomeRaw = point.outcome.rawValue
        self.createdAt = Date()
    }

    var point: ShotPoint { ShotPoint(x: x, y: y, outcome: ShotOutcome(rawValue: outcomeRaw) ?? .saved) }
}

extension Session {
    var goalieStats: GoalieStats? {
        guard playedGoalie, saves != nil || goalsAgainst != nil else { return nil }
        return GoalieStats(saves: saves ?? 0, goalsAgainst: goalsAgainst ?? 0)
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        Session.self, Skill.self, SkillLearning.self, SkillAttempt.self,
        DailyJournal.self, PhotoAsset.self,
        Skate.self, RunnerSet.self, RunnerInstallation.self, SharpeningLog.self, EquipmentUsage.self,
        Rink.self,
        LockerProfile.self, StickerPlacement.self, EarnedSticker.self, GearItem.self,
        ShotMark.self, DrillLog.self, PracticeRoutine.self,
        Team.self, TeamMember.self, TeamEvent.self,
        BodyCheck.self,
        RecordTemplate.self,
        PracticeGoal.self, TimeTrialRecord.self, PeriodReview.self,
        InboxEntry.self,
    ]

    /// - Parameter url: 시험에서만 쓴다(임시 폴더의 저장소). 없으면 앱 기본 자리.
    static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(models)
        let config = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// 앱 기본 저장소 파일 자리. 저장소를 열기 전에(백업 바꿔 넣기) 알아야 해서 같은 설정으로 계산만 한다.
    /// 경로를 짐작해 적지 않는다: 틀리면 빈 새 저장소가 생겨 기록이 사라진 것처럼 보인다.
    static var storeURL: URL {
        ModelConfiguration(schema: Schema(models), isStoredInMemoryOnly: false, cloudKitDatabase: .none).url
    }
}
