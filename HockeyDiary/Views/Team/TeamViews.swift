import SwiftUI
import SwiftData
import PhotosUI
import HockeyCore

/// 우리 팀 홈: 팀 이름, 다음 일정, 명단. 모든 것은 이 아이폰 안에만 있고, 공유는 이미지·글로 한다.
struct TeamView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Team.createdAt) private var teams: [Team]
    @Query(sort: \TeamMember.createdAt) private var allMembers: [TeamMember]
    @Query(sort: \TeamEvent.at) private var allEvents: [TeamEvent]

    @State private var newTeamName = ""
    @State private var editingMember: TeamMember?
    @State private var addingMember = false
    @State private var pastingRoster = false
    @State private var addingEvent = false
    @State private var renaming = false
    @State private var addingTeam = false
    @State private var addedTeamName = ""
    @State private var confirmingDeleteTeam = false
    @State private var logoItem: PhotosPickerItem?
    @State private var logoFailed = false
    /// 지금 보고 있는 팀. 홈에서 들어온 팀 화면과 팀 탭이 같은 팀을 본다.
    @AppStorage("selectedTeamID") private var selectedTeamID = ""

    private var team: Team? { teams.first { $0.id.uuidString == selectedTeamID } ?? teams.first }
    private var members: [TeamMember] { allMembers.filter { $0.teamID == team?.id && $0.isActive } }
    private var events: [TeamEvent] { allEvents.filter { $0.teamID == team?.id } }
    private var upcoming: [TeamEvent] { events.filter { $0.at >= Calendar.current.startOfDay(for: Date()) } }
    private var past: [TeamEvent] { events.filter { $0.at < Calendar.current.startOfDay(for: Date()) }.reversed() }
    /// 이 팀 일정에서 점수판으로 고른 골 합계.
    private func goals(_ m: TeamMember) -> String? {
        let n = events.reduce(0) { $0 + ($1.goals[m.id] ?? 0) }
        return n == 0 ? nil : "\(n)골"
    }
    /// 팀원별 출석(지난 일정 기준). 누가 꾸준히 오는지 라인업 짤 때 본다.
    private func attendance(_ m: TeamMember) -> CoachTools.AttendanceRecord {
        CoachTools.attendance(of: m.id, joinedAt: m.createdAt, events: events.map { ($0.at, $0.attendance) }, now: Date())
    }

    var body: some View {
        Group {
            if let team {
                teamBody(team)
            } else {
                createBody
            }
        }
        .screenBackground()
        // 제목은 늘 '팀'. 팀 이름은 화면 안 이름표에 둔다(제목에 팀 이름이 먼저 오면 어느 화면인지 안 보인다는 피드백, 2026-11-20).
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        ScreenHeader(eyebrow: "", title: "팀", subtitle: "일정·참석·라인업, 여기서 다 챙겨요.")
    }

    private var createBody: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                Card(tint: Theme.cobalt) {
                    Text("우리 팀 만들기").font(.title3.bold()).foregroundStyle(.white)
                    Text("경기 일정과 참석, 라인업을 정리해서 카톡에 이미지나 글로 올릴 수 있어요. 팀 정보는 이 아이폰에만 저장돼요.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                }
                Card {
                    TextField("팀 이름 (예: 목동 펭귄스)", text: $newTeamName)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        let t = Team(name: newTeamName.trimmingCharacters(in: .whitespaces))
                        context.insert(t)
                        context.saveOrReport()
                    } label: { Text("만들기").frame(maxWidth: .infinity, minHeight: Theme.touch) }
                        .buttonStyle(PinkButtonStyle())
                        .disabled(newTeamName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(16)
        }
    }

    private func teamBody(_ team: Team) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                teamPicker(team)
                // 이름표: 팀 이름은 여기서 보고 여기서 바꾼다.
                Card {
                    HStack(spacing: 10) {
                        if let logo = team.logoData {
                            PhotoThumb(data: logo, size: 44, corner: 22).accessibilityLabel("팀 로고")
                        } else {
                            AppIcon("person.3.fill").font(.title3).foregroundStyle(Theme.accent)
                        }
                        Text(team.name).font(.title3.bold()).foregroundStyle(Theme.title).lineLimit(1)
                        Spacer()
                        Button("이름 바꾸기") { newTeamName = team.name; renaming = true }
                            .font(.subheadline).foregroundStyle(Theme.accent)
                    }
                    .frame(minHeight: Theme.touch)
                    // 로고는 사진 선택기로 고른 한 장만 받는다(앨범 권한을 묻지 않는다).
                    HStack(spacing: 16) {
                        PhotosPicker(selection: $logoItem, matching: .images) {
                            Label(team.logoData == nil ? "로고 넣기" : "로고 바꾸기", icon: "photo")
                        }
                        if team.logoData != nil {
                            Button("로고 빼기", role: .destructive) { team.logoData = nil; context.saveOrReport() }
                        }
                        Spacer()
                    }
                    .font(.subheadline)
                }
                Card {
                    CardHeader(title: "다음 일정", systemImage: "calendar", trailing: upcoming.isEmpty ? nil : "\(upcoming.count)개")
                    if upcoming.isEmpty {
                        EmptyHint(text: "다음 경기나 연습 일정을 넣어 보세요. 일정마다 참석을 체크하고 라인업을 짤 수 있어요.", systemImage: "calendar.badge.plus")
                    }
                    ForEach(upcoming) { e in
                        NavigationLink { TeamEventView(event: e, team: team) } label: { eventRow(e, teamName: team.name) }.buttonStyle(.plain)
                    }
                    Button { addingEvent = true } label: { Label("일정 추가", icon: "plus") }
                }
                Card {
                    CardHeader(title: "명단", systemImage: "person.3.fill", trailing: "\(members.count)명")
                    if members.isEmpty {
                        EmptyHint(text: "팀원을 넣어두면 참석 체크와 라인업에서 바로 고를 수 있어요. 용병도 넣을 수 있어요.")
                    }
                    ForEach(members) { m in
                        Button { editingMember = m } label: {
                            HStack {
                                Text(m.position.short).font(.caption.bold()).foregroundStyle(.white)
                                    .frame(width: 26, height: 26).background(m.position == .goalie ? Theme.neonPink : Theme.cobalt, in: Circle())
                                Text(m.display).foregroundStyle(Theme.title)
                                if m.isGuest { StatusTag(text: "용병") }
                                Spacer()
                                let t = [attendance(m).text, goals(m)].compactMap({ $0 }).joined(separator: " · ")
                                if !t.isEmpty {
                                    Text(t).font(.caption.monospacedDigit()).foregroundStyle(Theme.inkSecondary)
                                        .accessibilityIdentifier("출석-\(m.name)")
                                }
                                AppIcon("chevron.right").font(.caption).foregroundStyle(Theme.inkSecondary)
                            }
                            .frame(minHeight: 40)
                        }
                        .buttonStyle(.plain)
                    }
                    HStack(spacing: 16) {
                        Button { addingMember = true } label: { Label("팀원 추가", icon: "person.badge.plus") }
                        // 20명을 하나씩 넣다 지친다. 단톡방 명단을 붙여 넣으면 한꺼번에.
                        Button { pastingRoster = true } label: { Label("명단 붙여 넣기", icon: "doc.on.clipboard") }
                    }
                }
                if !past.isEmpty {
                    Card {
                        CardHeader(title: "지난 일정", systemImage: "clock.arrow.circlepath")
                        ForEach(past.prefix(10)) { e in
                            NavigationLink { TeamEventView(event: e, team: team) } label: { eventRow(e, teamName: team.name) }.buttonStyle(.plain)
                        }
                    }
                }
                Text("팀 정보는 이 아이폰에만 있어요. 공유하려면 일정 화면에서 이미지나 글로 올려요.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary).frame(maxWidth: .infinity, alignment: .leading)
                Button(role: .destructive) { confirmingDeleteTeam = true } label: {
                    Label("이 팀 지우기", icon: "trash").frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
            }
            .padding(16)
        }
        .onChange(of: logoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let small = ImageShrinker.jpeg(from: data, maxSide: 512) {
                    team.logoData = small
                    context.saveOrReport()
                } else {
                    logoFailed = true
                }
                logoItem = nil
            }
        }
        .alert("로고를 불러오지 못했어요", isPresented: $logoFailed) { Button("확인", role: .cancel) {} } message: { Text("다른 사진을 골라 주세요.") }
        .alert("새 팀", isPresented: $addingTeam) {
            TextField("팀 이름", text: $addedTeamName)
            Button("만들기") {
                let name = addedTeamName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let t = Team(name: name)
                context.insert(t)
                context.saveOrReport()
                selectedTeamID = t.id.uuidString
            }
            .disabled(addedTeamName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("취소", role: .cancel) {}
        }
        .confirmationDialog("\(team.name) 팀을 지울까요?", isPresented: $confirmingDeleteTeam, titleVisibility: .visible) {
            Button("지우기", role: .destructive) {
                selectedTeamID = teams.first { $0.id != team.id }?.id.uuidString ?? ""
                TeamStore.deleteTeam(team, context: context)
            }
        } message: {
            Text("이 팀의 명단과 일정 \(events.count)개가 같이 지워져요. 일정으로 만든 기록은 남아요.")
        }
        .alert("팀 이름", isPresented: $renaming) {
            TextField("팀 이름", text: $newTeamName)
            Button("저장") { team.name = newTeamName.trimmingCharacters(in: .whitespaces); context.saveOrReport() }
            Button("취소", role: .cancel) {}
        }
        .sheet(isPresented: $addingMember) { NavigationStack { TeamMemberEditor(team: team, member: nil) } }
        .sheet(isPresented: $pastingRoster) { NavigationStack { RosterPasteView(team: team) } }
        .sheet(item: $editingMember) { m in NavigationStack { TeamMemberEditor(team: team, member: m) } }
        .sheet(isPresented: $addingEvent) { NavigationStack { TeamEventEditor(team: team, event: nil) } }
    }

    /// 팀 고르기. 팀이 여럿이면 여기서 바꾸고, 새 팀도 여기서 더한다.
    private func teamPicker(_ current: Team) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(teams) { t in
                    let on = t.id == current.id
                    Button { selectedTeamID = t.id.uuidString } label: {
                        Text(t.name).font(.subheadline.bold()).lineLimit(1)
                            .foregroundStyle(on ? Color.white : Theme.accent)
                            .padding(.horizontal, 14).frame(minHeight: 36)
                            .background(on ? Theme.cobalt : Theme.cobaltSoft, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("팀 \(t.name)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                Button { addedTeamName = ""; addingTeam = true } label: {
                    Label("팀 추가", icon: "plus").font(.subheadline.bold())
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.4)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
            }
        }
    }

    private func eventRow(_ e: TeamEvent, teamName: String) -> some View {
        let going = e.attendance.count(.going, among: members.map(\.id))
        let cal = Calendar.current
        // 날짜 칸은 숫자와 요일 두 줄만. '20일'을 좁은 칸에 넣으면 '20 / 일 / 금' 세 줄로 갈라졌다(피드백 2026-11-20).
        let day = cal.component(.day, from: e.at)
        let weekday = e.at.formatted(.dateTime.weekday(.abbreviated))
        // 이번 달이면 시간만, 다른 달이면 '12월 3일 오후 9:00'처럼 달까지 적는다.
        let sameMonth = cal.isDate(e.at, equalTo: Date(), toGranularity: .month)
        let when = sameMonth ? e.at.formatted(.dateTime.hour().minute()) : e.at.formatted(.dateTime.month().day().hour().minute())
        return HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text("\(day)").font(.title3.bold()).monospacedDigit().foregroundStyle(Theme.title)
                Text(weekday).font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            .lineLimit(1).fixedSize()
            .frame(width: 40)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(day)일 \(weekday)요일")
            VStack(alignment: .leading, spacing: 2) {
                Text(e.matchTitle(teamName: teamName)).font(.subheadline.bold()).foregroundStyle(Theme.title)
                // 종류는 제목에서 빼고 여기 적는다(상대가 없으면 제목이 곧 종류라 겹치지 않게 뺀다).
                Text("\(e.opponent.isEmpty ? "" : "\(e.kind.title) · ")\(when)\(e.rinkName.isEmpty ? "" : " · \(e.rinkName)")").font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            Spacer()
            if !members.isEmpty {
                StatusTag(text: "참석 \(going)", kind: going >= 10 ? .success : .neutral)
            }
            AppIcon("chevron.right").font(.caption).foregroundStyle(Theme.inkSecondary)
        }
        .frame(minHeight: Theme.touch)
        // 제목 오른쪽 빈 자리도 눌리게 한다(.plain 버튼은 그려진 곳만 눌린다).
        .contentShape(Rectangle())
    }
}

/// 팀원 추가·수정.
struct TeamMemberEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let team: Team
    let member: TeamMember?

    @State private var name = ""
    @State private var number = ""
    @State private var position: Position = .any
    @State private var isGuest = false
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                TextField("이름 또는 별명", text: $name)
                TextField("등번호", text: $number).keyboardType(.numberPad)
                LabeledChoice(title: "포지션", options: Position.allCases.map { ChoiceOption(value: $0, title: $0.title, art: .symbol($0 == .goalie ? "figure.hockey" : ($0 == .defense ? "shield.lefthalf.filled" : ($0 == .forward ? "bolt.fill" : "person")))) },
                              selection: $position, columns: 4, minHeight: 64)
                Toggle("용병", isOn: $isGuest)
            } footer: {
                Text("이름은 이 아이폰에만 저장되지만 공유 이미지에는 들어가요. 본인이 괜찮다고 한 이름으로 적어 주세요.")
            }
            if let member {
                Section {
                    Button("명단에서 빼기", role: .destructive) {
                        member.isActive = false
                        context.saveOrReport()
                        dismiss()
                    }
                } footer: { Text("지난 일정의 참석·라인업 기록은 그대로 남아요.") }
            }
        }
        .navigationTitle(member == nil ? "팀원 추가" : "팀원")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("저장", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
        }
        .onAppear {
            guard !loaded, let member else { return }
            loaded = true
            name = member.name; number = member.number; position = member.position; isGuest = member.isGuest
        }
    }

    private func save() {
        let target = member ?? { let m = TeamMember(teamID: team.id, name: ""); context.insert(m); return m }()
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.number = number.filter(\.isNumber)
        target.position = position
        target.isGuest = isGuest
        context.saveOrReport()
        dismiss()
    }
}

/// 일정 추가·수정.
struct TeamEventEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let team: Team
    let event: TeamEvent?

    @State private var at = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var minutes = 90
    @State private var kind: ActivityType = .regularGame
    @State private var rinkName = ""
    @State private var opponent = ""
    @State private var memo = ""
    @State private var loaded = false
    @State private var confirmingDelete = false
    /// 새 일정만: 같은 요일·시간으로 몇 주 만들지(1 = 한 번만).
    @State private var weeks = 1

    var body: some View {
        Form {
            Section {
                LabeledChoice(title: "종류",
                              options: [ActivityType.regularGame, .miniGame, .freePractice, .lesson].map { ChoiceOption(value: $0, title: $0.title, art: .symbol($0.systemImage)) },
                              selection: $kind, columns: 4, minHeight: 64)
                DatePicker("언제", selection: $at)
                Stepper("소요 시간 \(minutesText(minutes))", value: $minutes, in: 30...240, step: 15)
                if event == nil {
                    // 매주 같은 시간 훈련을 매번 새로 만들지 않게.
                    Stepper(weeks == 1 ? "반복 안 함" : "\(weeks)주 동안 매주 반복", value: $weeks, in: 1...12)
                }
            } footer: {
                if event == nil && weeks > 1 {
                    Text("같은 요일·시간으로 \(weeks)개를 만들어요. 마지막 날: \(CoachTools.weeklyDates(from: at, weeks: weeks).last!.formatted(.dateTime.month().day().weekday(.abbreviated))).")
                }
            }
            Section("어디서") { RinkNameField(text: $rinkName) }
            if kind.isGame { Section("상대") { TextField("상대 팀", text: $opponent) } }
            Section("메모") { TextField("저지 색, 회비, 집합 시간…", text: $memo, axis: .vertical) }
            if event != nil {
                Section { Button("이 일정 지우기", role: .destructive) { confirmingDelete = true } }
            }
        }
        .navigationTitle(event == nil ? "일정 추가" : "일정 고치기")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("저장", action: save) }
        }
        .confirmationDialog("이 일정을 지울까요?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("지우기", role: .destructive) {
                if let event { let ctx = context; dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { ctx.delete(event); ctx.saveOrReport(); Task { await TeamReminder.reschedule(ctx); await CareReminderService.reschedule(ctx) } } }
            }
        }
        .onAppear {
            guard !loaded, let event else { return }
            loaded = true
            at = event.at; minutes = event.minutes; kind = event.kind; rinkName = event.rinkName; opponent = event.opponent; memo = event.memo
        }
    }

    private func save() {
        let target = event ?? { let e = TeamEvent(teamID: team.id, at: at); context.insert(e); return e }()
        target.at = at; target.minutes = minutes; target.kind = kind
        target.rinkName = rinkName.trimmingCharacters(in: .whitespaces); target.opponent = opponent.trimmingCharacters(in: .whitespaces); target.memo = memo
        if event == nil && weeks > 1 {
            for d in CoachTools.weeklyDates(from: at, weeks: weeks).dropFirst() {
                let e = TeamEvent(teamID: team.id, at: d)
                e.minutes = minutes; e.kind = kind; e.rinkName = target.rinkName; e.opponent = target.opponent; e.memo = memo
                context.insert(e)
            }
        }
        if !target.rinkName.isEmpty { RinkStore.touch(name: target.rinkName, context: context) }
        context.saveOrReport()
        let ctx = context
        Task { await CareReminderService.reschedule(ctx) }
        dismiss()
    }
}


/// 명단 붙여 넣기: 한 줄에 한 명. 등번호·포지션(G·D·F)은 줄에서 읽는다. 이미 있는 이름은 건너뛴다.
struct RosterPasteView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let team: Team
    @State private var text = ""

    private var existing: Set<String> { Set(TeamStore.members(of: team, context: context).map(\.name)) }
    private var lines: [CoachTools.RosterLine] { CoachTools.parseRoster(text).filter { !existing.contains($0.name) } }

    var body: some View {
        Form {
            Section {
                TextField("9 민수\n17 지훈 D\n30 골리킴 G", text: $text, axis: .vertical)
                    .lineLimit(6...14)
                    .accessibilityIdentifier("명단 칸")
            } footer: {
                Text("단톡방 명단을 그대로 붙여 넣어도 돼요. 한 줄에 한 명, 등번호와 포지션(G 골리 · D 수비 · F 공격)은 있으면 읽어요.")
            }
            if !lines.isEmpty {
                Section("추가할 사람 \(lines.count)명") {
                    ForEach(lines, id: \.name) { l in
                        HStack {
                            Text(l.number.isEmpty ? "–" : l.number).font(.subheadline.monospacedDigit().bold()).frame(width: 32, alignment: .leading)
                            Text(l.name)
                            Spacer()
                            if l.position != .any { Text(l.position.title).font(.caption).foregroundStyle(Theme.inkSecondary) }
                        }
                    }
                }
            }
        }
        .navigationTitle("명단 붙여 넣기")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(lines.isEmpty ? "추가" : "\(lines.count)명 추가") {
                    for l in lines {
                        let m = TeamMember(teamID: team.id, name: l.name)
                        m.number = l.number; m.position = l.position
                        context.insert(m)
                    }
                    context.saveOrReport()
                    dismiss()
                }
                .disabled(lines.isEmpty)
            }
        }
    }
}
