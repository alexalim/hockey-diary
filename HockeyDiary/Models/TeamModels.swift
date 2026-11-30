import Foundation
import SwiftData
import HockeyCore

// 우리 팀(아이폰 안에만 저장). 일정·명단·라인업을 적고 이미지·글로 공유한다. 서버 없음.

@Model
final class Team {
    var id: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date()
    /// 팀 로고(축소본). 사진 선택기로 고른 것만, 이 아이폰 안에만 저장한다.
    @Attribute(.externalStorage) var logoData: Data?

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
    }
}

@Model
final class TeamMember {
    var id: UUID = UUID()
    var teamID: UUID = UUID()
    var name: String = ""
    var number: String = ""
    var positionRaw: String = Position.any.rawValue
    /// 용병(정식 팀원 아님).
    var isGuest: Bool = false
    var isActive: Bool = true
    var createdAt: Date = Date()

    init(teamID: UUID, name: String) {
        self.id = UUID()
        self.teamID = teamID
        self.name = name
        self.createdAt = Date()
    }

    var position: Position {
        get { Position(rawValue: positionRaw) ?? .any }
        set { positionRaw = newValue.rawValue }
    }

    var display: String { number.isEmpty ? name : "\(number) \(name)" }
}

@Model
final class TeamEvent {
    var id: UUID = UUID()
    var teamID: UUID = UUID()
    var at: Date = Date()
    var minutes: Int = 90
    var kindRaw: String = ActivityType.regularGame.rawValue
    var rinkName: String = ""
    var opponent: String = ""
    var memo: String = ""
    var lineupJSON: String = "{}"
    var attendanceJSON: String = "{}"
    /// 점수판에서 고른 득점자: 팀원 id → 골 수.
    var goalsJSON: String = "{}"
    /// 이 일정으로 만든 경기 기록.
    var sessionID: UUID?
    var createdAt: Date = Date()

    init(teamID: UUID, at: Date) {
        self.id = UUID()
        self.teamID = teamID
        self.at = at
        self.createdAt = Date()
    }

    var kind: ActivityType {
        get { ActivityType(rawValue: kindRaw) ?? .regularGame }
        set { kindRaw = newValue.rawValue }
    }

    var lineup: Lineup {
        get { Lineup.decode(lineupJSON) }
        set { lineupJSON = newValue.encode() }
    }

    var attendance: AttendanceSheet {
        get { AttendanceSheet.decode(attendanceJSON) }
        set { attendanceJSON = newValue.encode() }
    }

    var goals: [UUID: Int] {
        get { GoalTally.decode(goalsJSON) }
        set { goalsJSON = GoalTally.encode(newValue) }
    }

    var title: String { kind.title + (opponent.isEmpty ? "" : " vs \(opponent)") }
    /// 화면에 보이는 경기 제목. 같은 경기가 화면마다 다른 이름으로 나오지 않게 모든 화면이 이것만 쓴다.
    /// 상대가 있으면 "목동 펭귄스 vs 강남 베어스", 없으면 종류("정규게임"). 종류는 따로 작게 적는다.
    func matchTitle(teamName: String) -> String { opponent.isEmpty ? kind.title : "\(teamName) vs \(opponent)" }
    var whenText: String { at.formatted(.dateTime.month().day().weekday(.abbreviated).hour().minute()) }
}

enum TeamStore {
    static func team(_ context: ModelContext) -> Team? {
        try? context.fetch(FetchDescriptor<Team>(sortBy: [SortDescriptor(\.createdAt)])).first
    }

    static func teams(_ context: ModelContext) -> [Team] {
        (try? context.fetch(FetchDescriptor<Team>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    /// 팀을 지운다. 그 팀의 팀원(명단에서 뺀 사람 포함)과 일정도 같이 지운다. 일정으로 만든 기록은 남는다.
    static func deleteTeam(_ team: Team, context: ModelContext) {
        let id = team.id
        let members = (try? context.fetch(FetchDescriptor<TeamMember>())) ?? []
        for m in members where m.teamID == id { context.delete(m) }
        for e in events(of: team, context: context) { context.delete(e) }
        context.delete(team)
        context.saveOrReport()
    }

    static func members(of team: Team, context: ModelContext) -> [TeamMember] {
        let all = (try? context.fetch(FetchDescriptor<TeamMember>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        return all.filter { $0.teamID == team.id && $0.isActive }
    }

    static func events(of team: Team, context: ModelContext) -> [TeamEvent] {
        let all = (try? context.fetch(FetchDescriptor<TeamEvent>(sortBy: [SortDescriptor(\.at)]))) ?? []
        return all.filter { $0.teamID == team.id }
    }

    /// 일정으로 경기 기록을 만든다(상대·링크장·날짜 미리 채움). 이미 만들었으면 그 기록.
    @MainActor
    static func makeSession(for event: TeamEvent, context: ModelContext) -> Session {
        if let id = event.sessionID,
           let found = (try? context.fetch(FetchDescriptor<Session>()))?.first(where: { $0.id == id }) {
            return found
        }
        let s = Session(type: event.kind, startsAt: event.at, minutes: event.minutes)
        s.opponent = event.opponent
        s.rinkName = event.rinkName
        s.surface = event.rinkName.isEmpty ? .unknown : .indoorRink
        context.insert(s)
        event.sessionID = s.id
        context.saveOrReport()
        return s
    }
}
