import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import HockeyCore

/// 홈 (S01). 오늘 카드, 빠른 기록, 다음 목표, 최근 피드백, 연마 점검.
struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Binding var newEntry: NewEntry?

    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    @Query(sort: \DailyJournal.entryDate, order: .reverse) private var journals: [DailyJournal]
    @Query(sort: \RunnerSet.createdAt) private var runners: [RunnerSet]
    @Query private var skates: [Skate]
    @Query(sort: \TeamEvent.at) private var teamEvents: [TeamEvent]
    @Query private var teams: [Team]
    @Query(sort: \BodyCheck.day, order: .reverse) private var checks: [BodyCheck]
    @Query private var periodReviews: [PeriodReview]
    @AppStorage(HealthPrefs.enabledKey) private var healthOn = false
    /// 이번 주 컨디션 등급(컨디션 흐름과 같은 규칙·같은 값).
    @State private var conditionReading: ConditionReading?

    @State private var showingSettings = false
    /// 쓰는 방식. 하키 시작 준비(입문 전)면 첫 기록을 남기기 전까지 홈이 '첫 빙판까지'로 바뀐다.
    /// 데일리 기록이면 하키 카드 대신 일기·몸 상태가 앞에 온다. 무엇을 보일지는 useMode.shows(_:)에 묻는다.
    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    @State private var running: RoutineRun?
    private var intro: Bool { FirstIce.isActive(prestarter: useMode.shows(.firstIce), hasSessions: !sessions.isEmpty) }
    @State private var editingNickname = false
    @State private var nicknameDraft = ""
    /// 홈에서 밀어 여는 화면(팀·뭐할까).
    @State private var homeScreen: HomeScreen?
    @AppStorage(MyPrefs.nicknameKey) private var nickname = ""
    @Environment(AppJumper.self) private var jumper: AppJumper?
    @State private var showingEdit = false
    @AppStorage(RestPrefs.key) private var restJSON = "[]"
    @AppStorage("homeBlocks") private var orderRaw = HomeBlock.defaultOrder
    @AppStorage("homeHidden") private var hiddenRaw = ""

    private var resting: Bool { RestPrefs.isResting(restJSON) }
    private var visibleBlocks: [HomeBlock] {
        let hidden = Set(hiddenRaw.split(separator: ",").map(String.init))
        return HomeBlock.order(orderRaw).filter { !hidden.contains($0.rawValue) }
    }
    private var health = StoreHealth.shared
    private var nudge = WorkoutNudgeService.shared
    @AppStorage(WorkoutNudgeService.notifyKey) private var nudgeNotify = false
    @State private var nudgeDenied = false
    @Environment(\.scenePhase) private var scenePhase

    init(newEntry: Binding<NewEntry?>) {
        _newEntry = newEntry
    }

    private var todaySessions: [Session] { sessions.filter { Calendar.current.isDateInToday($0.startsAt) } }
    private var todayJournal: DailyJournal? { journals.first { Calendar.current.isDateInToday($0.entryDate) } }
    private var lastWithGoal: Session? { sessions.first { !$0.nextGoal.isEmpty } }
    private var lastLesson: Session? { sessions.first { $0.type == .lesson } }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if dashboard { dashboardContent } else { fullContent }
            }
            .padding(.horizontal, Theme.screenPadding).padding(.vertical, 12)
        }
        // 설정 버튼은 두 홈(요약판·전체) 모두에 있어야 해서 인사말이 아니라 바깥에 단다.
        .toolbar { BarAction(icon: "gearshape.fill", label: "설정") { showingSettings = true } }
        .screenBackground()
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingSettings) { NavigationStack { SettingsView() } }
        .onChange(of: jumper?.pendingSettings) { _, on in if on == true { showingSettings = true; jumper?.pendingSettings = false } }
        .navigationDestination(item: $homeScreen) { d in
            switch d {
            case .team: TeamView()
            case .whatNow: WhatNowView(newEntry: $newEntry)
            case .explore: ExploreView()
            case .rinks: RinkFinderView()
            case .starterGear: StarterGearView()
            }
        }
        .onChange(of: jumper?.pendingHome) { _, d in if let d { homeScreen = d; jumper?.pendingHome = nil } }
        .sheet(isPresented: $showingEdit) { NavigationStack { HomeEditView() } }
        .fullScreenCover(item: $running) { run in NavigationStack { RoutineRunView(run: run) } }
        // 빠른 시작·오늘 일기 카드 둘 다 쓴다(데일리 기록에선 빠른 시작이 없다).
        .sheet(item: $editingJournal) { j in NavigationStack { JournalEditorView(journal: j) } }
        // 아이폰 설정에서 알림을 끄면 '알려 주기'는 켜진 채 알림만 안 왔다. 운동 카드에 꺼져 있다고 알린다.
        .task(id: scenePhase) {
            if scenePhase == .active { nudgeDenied = await NotificationAuth.deniedNote(current: nudgeDenied, toggleOn: nudgeNotify); await OutdoorService.shared.refresh() }
        }
    }

    /// 보통·자세히 홈(카드 전부). 데일리 기록·입문 전의 간단 홈도 여기서 홈 꾸미기 카드만 뺀다.
    @ViewBuilder
    private var fullContent: some View {
        greetingHeader
        if health.openFailed || health.lastSaveFailed { storeWarning }
        if health.restoredFrom != nil || health.restoreFailed || health.restoreUndone { restoreNotice }
        // 매일 여는 화면이라 '다음 경기 → 오늘 할 일 → 바로 기록'을 먼저 둔다. 한 번만 묻는 실력 질문은 아래로.
        // 팀·뭐할까는 하단 탭에서 빠져 여기로 왔다. 다른 카드(다음 경기·운동·오늘 할 일)에 밀려 첫 화면 밖으로
        // 내려가면 '없어졌다'고 느낀다(빌드 80 실기기). 그래서 인사말 바로 아래 맨 위에 둔다.
        if useMode.shows(.teams) { shortcutRow }
        // 워치·가민이 잰 운동이 아직 기록에 없으면 묻는다(알림을 놓친 경우에도 보이게).
        // 쓰는 방식 질문보다 위에 둔다. 질문 카드가 커져(모드 선택) 이 카드가 첫 화면 밖으로 밀렸다.
        unloggedWorkoutCard
        // 처음 온 사람(기록 없음)에겐 실력 질문을 먼저. 아래에 두면 퀘스트·몸 상태에 밀려 안 보였다.
        if sessions.isEmpty { levelCard }
        // 입문 전: 0회·60분 퀘스트·연마 같은 '이미 타는 사람' 카드 대신 첫 빙판까지 할 일.
        if intro { FirstIceCard { openFirstIce($0) } }
        if useMode.shows(.nextGame) { nextGameHero }
        // 데일리 기록: 하키 안내(경기·목표) 대신 오늘 일기 카드.
        if useMode.shows(.hockeyEntries) { promptCard } else { journalCard }
        if !intro && useMode.shows(.hockeyQuickStart) {
            SectionHeader(title: "바로 기록하기")
            quickButtons
            if let focus = LevelHome.focus(PlayerLevel(rawValue: levelRaw)) {
                LevelFocusCard(focus: focus, sessions: sessions)
            }
        }
        if !intro {
            bodyCard
            // '이번 주 하키'는 빙판 횟수라 데일리 기록에선 일기·몸 상태 주간 목표로 바꾼다.
            if useMode.shows(.hockeyQuests) { weekCard } else { dailyQuestCard }
            // 끝난 주·달에 기록이 있고 아직 안 돌아봤을 때만 보인다(평소엔 자리를 차지하지 않는다).
            if useMode.shows(.hockeyEntries) { PeriodReviewPromptCard() }
        }
        if !sessions.isEmpty { levelCard }
        // 간단 홈: 홈 꾸미기 카드(퀘스트·목표·피드백·연마·팀·최근 기록)를 빼고, 어디서 바꾸는지 한 줄로 알린다.
        if simpleHome {
            Button { showingSettings = true } label: {
                Text("기록 방식이 '간단'이라 자주 쓰는 카드만 보여요. 설정 › 기록 방식에서 바꿀 수 있어요.")
                    .font(.footnote).foregroundStyle(Theme.inkSecondary).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: Theme.touch)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home-simple-note")
        } else {
            ForEach(visibleBlocks.filter(showsBlock)) { b in block(b) }
            Button { showingEdit = true } label: {
                Label("홈 꾸미기", icon: "slider.horizontal.3").font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: Theme.touch)
            }
            .buttonStyle(.plain).foregroundStyle(Theme.accent)
        }
    }

    // MARK: - 간단 홈: 한 화면 요약판

    /// 하키 일기의 간단 홈은 스크롤 없이 한 화면에 보이는 요약판(12-08). 자세한 건 눌러서 들어간다.
    /// 데일리 기록·입문 전은 홈 모양이 달라 전체 홈에서 카드만 줄인다.
    private var dashboard: Bool { simpleHome && useMode == .hockey && !intro }

    @ViewBuilder
    private var dashboardContent: some View {
        compactHeader
        if health.openFailed || health.lastSaveFailed { storeWarning }
        if health.restoredFrom != nil || health.restoreFailed || health.restoreUndone { restoreNotice }
        if useMode.shows(.teams) { shortcutRow }
        alertBanner
        // 레벨을 안 정하고 '간단'을 고른 경우에만 나온다(레벨에 맞춤이면 레벨이 있어야 간단이 된다).
        levelCard
        HStack(alignment: .top, spacing: 10) {
            nextGameTile
            weekTile
        }
        .fixedSize(horizontal: false, vertical: true)
        bodyCard
        SectionHeader(title: "바로 기록하기")
        quickButtons
    }

    /// 날짜·레벨과 인사 한 줄. 오른쪽은 간단·보통 전환.
    private var compactHeader: some View {
        let badge = LevelHome.badge(level: PlayerLevel(rawValue: levelRaw), startYear: startYear == 0 ? nil : startYear)
        return HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(Date().formatted(.dateTime.weekday(.wide).month().day()))
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.inkSecondary)
                    // 레벨은 누르면 설정에서 바꾼다.
                    if let badge {
                        Button { showingSettings = true } label: {
                            HStack(spacing: 2) {
                                Text(badge).font(.system(size: 12, weight: .bold))
                                AppIcon("chevron.right").font(.system(size: 9, weight: .bold))
                            }
                            .foregroundStyle(Theme.accentText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("실력 \(badge), 설정에서 바꾸기")
                        .accessibilityIdentifier("home-level-badge")
                    }
                }
                Text(nickname.isEmpty ? greetingTitle : "\(nickname) 님, \(greetingTitle)")
                    .font(.title3.bold()).foregroundStyle(Theme.title).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            viewSwitch
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 홈에서 바로 바꾸는 간단·보통(12-08: 설정 속에 있으면 못 찾는다). 기록 방식과 같은 값이라 입력 칸도 같이 바뀐다.
    /// '자세히'를 쓰던 사람이 '보통'을 눌러도 이미 간단이 아니면 그대로 둔다.
    private var viewSwitch: some View {
        HStack(spacing: 0) {
            switchSegment("간단", on: simpleHome, id: "home-view-simple") { modeRaw = RecordMode.simple.rawValue }
            switchSegment("보통", on: !simpleHome, id: "home-view-normal") { modeRaw = RecordMode.normal.rawValue }
        }
        .padding(2)
        .background(Theme.cobaltSoft, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("홈 보기")
    }

    private func switchSegment(_ title: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button { if !on { withAnimation(.snappy) { action() } } } label: {
            Text(title).font(.footnote.bold())
                .foregroundStyle(on ? .white : Theme.accentText)
                .padding(.horizontal, 12).frame(minHeight: 32)
                .background(on ? Theme.cobalt : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    /// 끝난 주·달 돌아보기가 지금 떠야 하는지(PeriodReviewPromptCard와 같은 규칙).
    private var reviewDue: Bool {
        PeriodReviewRule.due(now: Date(), sessionDates: sessions.map(\.startsAt),
                             reviewed: periodReviews.map { (kind: $0.kind, start: $0.start) }) != nil
    }

    /// 그때만 뜨는 알림(기록 안 된 운동 → 돌아보기 → 지금 할 일)을 한 줄 하나로. 여럿이면 첫 번째만 보이고 나머지는 개수로.
    /// 배너 두 줄이 같이 뜨면 바로 기록하기가 첫 화면 밖으로 밀렸다(예시 데이터, 12-08).
    @ViewBuilder
    private var alertBanner: some View {
        let p = prompt
        let review = reviewDue
        if let w = nudge.pending.first {
            let asHockey = useMode.shows(.workoutAsHockey)
            banner(icon: "applewatch.radiowaves.left.and.right",
                   text: asHockey ? "\(w.activityName), 기록할까요?" : "\(w.dayWord) 운동, 일기에 남길까요?",
                   more: nudge.pending.count - 1 + (review ? 1 : 0) + (p == nil ? 0 : 1),
                   action: { newEntry = asHockey ? .workout(w) : .journal(w.start) },
                   secondary: ("넘기기", { withAnimation { nudge.skip(w) } }))
        } else if review {
            PeriodReviewPromptCard(compact: true, more: p == nil ? 0 : 1)
        } else if let p {
            switch p {
            case .resting:
                banner(icon: "moon.zzz.fill", text: "쉬는 중이에요", more: 0, action: nil,
                       secondary: ("끝내기", { restJSON = RestPrefs.toggled(restJSON) }))
            case .logEvent(let title):
                banner(icon: "pencil.and.list.clipboard", text: "\(title) 끝났죠? 바로 남겨요", more: 0) {
                    let kind = teamEvents.first { $0.title == title && $0.sessionID == nil }.flatMap { ActivityType(rawValue: $0.kindRaw) } ?? .regularGame
                    newEntry = .session(kind)
                }
            case .beforeEvent(let title, let at):
                banner(icon: "calendar.badge.clock", text: "오늘 \(at.formatted(date: .omitted, time: .shortened)) \(title)", more: 0, action: nil)
            case .morningGoal(let goal):
                banner(icon: "target", text: "오늘 해볼 거: \(goal)", more: 0, action: nil)
            case .eveningJournal:
                banner(icon: "book.fill", text: "오늘 어땠어요? 한 줄 남겨요", more: 0) { newEntry = .journal(Date()) }
            }
        }
    }

    private func banner(icon: String, text: String, more: Int, action: (() -> Void)?,
                        secondary: (String, () -> Void)? = nil) -> some View {
        HStack(spacing: 8) {
            Button { action?() } label: {
                HStack(spacing: 8) {
                    AppIcon(icon).foregroundStyle(Theme.neonPink)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(text).font(.subheadline.bold()).foregroundStyle(Theme.title).lineLimit(2)
                        if more > 0 { Text("알림 \(more)개 더").font(.caption2).foregroundStyle(Theme.inkSecondary) }
                    }
                    Spacer(minLength: 0)
                    if action != nil { AppIcon("chevron.right").font(.caption).foregroundStyle(Theme.inkSecondary) }
                }
                .frame(minHeight: Theme.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(action == nil)
            if let secondary {
                Button(secondary.0, action: secondary.1).font(.footnote.weight(.semibold)).buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .background(Theme.neonPink.opacity(0.12), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dash-alert")
    }

    /// 다음 경기 타일. 일정이 없으면 비우고 '이번 주 하키'가 가로를 다 쓴다.
    @ViewBuilder
    private var nextGameTile: some View {
        if let next = teamEvents.first(where: { $0.at >= Calendar.current.startOfDay(for: Date()) }),
           let team = teams.first(where: { $0.id == next.teamID }) {
            NavigationLink { TeamEventView(event: next, team: team) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("다음 경기").font(.caption.bold()).foregroundStyle(.white.opacity(0.85))
                    Text(next.at.formatted(.dateTime.month(.defaultDigits).day().weekday(.abbreviated).hour().minute()))
                        .font(.caption).foregroundStyle(.white.opacity(0.9))
                    Text(next.matchTitle(teamName: team.name))
                        .font(.subheadline.bold()).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dash-next-game")
        }
    }

    /// 이번 주 하키 타일. 누르면 성장 탭에서 자세히 본다.
    private var weekTile: some View {
        let goal = 2
        return Button { jumper?.go(.tab(.growth)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label("이번 주 하키", icon: "target").font(.subheadline.bold()).foregroundStyle(Theme.title)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(weekCount)").font(.system(size: 28, weight: .bold)).foregroundStyle(Theme.title)
                    Text("/ \(goal)회").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                }
                ProgressView(value: Double(min(weekCount, goal)), total: Double(goal))
                    .tint(weekCount >= goal ? Theme.success : Theme.cobalt)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dash-week")
    }

    /// 홈 꾸미기 블록 중 지금 보일 것. 입문 전엔 '이미 타는 사람' 카드(퀘스트·연마)를, 데일리 기록엔 하키 카드를 뺀다.
    private func showsBlock(_ b: HomeBlock) -> Bool {
        switch b {
        case .quest: return !intro && useMode.shows(.hockeyQuests)
        case .sharpening: return !intro && useMode.shows(.sharpening)
        case .team: return useMode.shows(.teams)
        case .goal, .feedback, .recent: return useMode.shows(.hockeyEntries)
        }
    }

    // MARK: - 데일리 기록: 오늘 일기 · 이번 주 기록 목표

    /// 오늘 일기가 있으면 그 내용과 이어 쓰기, 없으면 쓰기 버튼.
    private var journalCard: some View {
        Card(tint: Theme.mintSoft) {
            Label("오늘 일기", icon: "book.fill").font(.headline).foregroundStyle(Theme.title)
            if let j = todayJournal {
                Text(j.body.isEmpty ? "오늘 기분을 남겼어요." : j.body)
                    .font(.subheadline).foregroundStyle(Theme.title).lineLimit(3)
                Button { editingJournal = j } label: {
                    Text("오늘 일기 이어 쓰기").frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
                .buttonStyle(.bordered).tint(Theme.mintText)
            } else {
                Text("한 줄이면 돼요. 있었던 일과 기분을 남겨요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                Button { newEntry = .journal(Date()) } label: {
                    Text("오늘 일기 쓰기").frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
                .buttonStyle(PinkButtonStyle())
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-journal")
    }

    /// 이번 주 일기·몸 상태 목표(데일리 기록의 퀘스트). 쉬는 중이면 숨긴다.
    @ViewBuilder
    private var dailyQuestCard: some View {
        if !resting {
            let weekly = Quest.weeklyProgress(now: Date(),
                                              facts: QuestStore.facts(sessions: [], drills: [], checks: checks, journals: journals),
                                              level: nil, mode: useMode)
            Card {
                CardHeader(title: "이번 주 기록 목표", systemImage: "flag.checkered")
                ForEach(weekly) { p in QuestRow(progress: p, compact: true) }
            }
        }
    }

    /// '첫 빙판까지' 한 단계로 간다.
    private func openFirstIce(_ s: FirstIce.Step) {
        switch s {
        case .watch: homeScreen = .explore
        case .stickhandle:
            if let d = DrillCatalog.drill("office-ball") { running = RoutineRun(single: d) } else { newEntry = .practice }
        case .rink: homeScreen = .rinks
        case .gear: homeScreen = .starterGear
        case .firstSkate: newEntry = .firstSkate
        }
    }

    /// 팀과 뭐할까는 하단 메뉴에서 빠졌다. 홈에서 들어간다.
    // MARK: - 인사말(닉네임 바로 고치기)

    /// 닉네임에 꼬불 밑줄과 연필을 달아, 누르면 그 자리에서 고친다(설정까지 안 가도 되게).
    /// 닉네임이 길어도 깨지지 않게 '닉네임님,' / '오늘도 즐겁게 타요.' 두 줄로 둔다.
    private var greetingHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date().formatted(.dateTime.weekday(.wide).month().day()).uppercased())
                .font(.system(size: 12, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.inkSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Button {
                    nicknameDraft = nickname
                    editingNickname = true
                } label: {
                    // 비어 있을 땐 '닉네임 님,'이 어색해서 무엇을 하라는지 보이는 말로.
                    Text(nickname.isEmpty ? "이름 정하기" : nickname)
                        .foregroundStyle(nickname.isEmpty ? Theme.inkTertiary : Theme.title)
                        .padding(.bottom, 4)
                        .background(alignment: .bottom) {
                            SquiggleLine().stroke(Theme.neonPink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                                .frame(height: 6)
                        }
                        // 연필은 꼬불 밑줄 끝에서 줄을 긋고 있는 모양(연필 끝이 줄 끝에 닿게).
                        .overlay(alignment: .bottomTrailing) {
                            AppIcon("pencil").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.neonPink)
                                .offset(x: 13, y: -2)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(nickname.isEmpty ? "닉네임 정하기" : "닉네임 \(nickname), 고치기")
                if !nickname.isEmpty { Text("님,").foregroundStyle(Theme.title).padding(.leading, 16) }
            }
            .font(.system(size: 30, weight: .bold))
            Text(greetingTitle).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.title)
            Text(greetingDetail)
                .font(.system(size: 14)).foregroundStyle(Theme.inkSecondary)
            // 레벨·구력. 누르면 설정에서 바꾼다(레벨이 홈을 바꾸니 지금 무엇인지 보여야 한다).
            // 오른쪽은 간단·보통 전환(하키 일기만 간단 요약판이 있다).
            HStack(alignment: .center, spacing: 8) {
            if useMode.shows(.hockeyEntries), !intro,
               let badge = LevelHome.badge(level: PlayerLevel(rawValue: levelRaw), startYear: startYear == 0 ? nil : startYear) {
                Button { showingSettings = true } label: {
                    HStack(spacing: 4) {
                        AppIcon("medal.fill").font(.caption)
                        Text(badge).font(.footnote.bold())
                        AppIcon("chevron.right").font(.caption2)
                    }
                    .foregroundStyle(Theme.accentText)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.cobaltSoft, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .accessibilityLabel("실력 \(badge), 설정에서 바꾸기")
                .accessibilityIdentifier("home-level-badge")
            }
            Spacer(minLength: 0)
            if useMode == .hockey && !intro { viewSwitch }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .alert("닉네임", isPresented: $editingNickname) {
            TextField("예: 하키왕", text: $nicknameDraft)
            Button("저장") { nickname = MyPrefs.clean(nicknameDraft) }
            Button("취소", role: .cancel) {}
        } message: {
            Text("홈 인사말에 나와요. \(MyPrefs.maxLength)자까지.")
        }
    }

    /// 인사말 둘째 줄. 데일리 기록은 하키 말 대신 하루 안부.
    private var greetingTitle: String {
        if !useMode.shows(.hockeyEntries) { return "오늘 하루 어땠어요?" }
        return intro ? "하키, 같이 시작해요." : "오늘도 즐겁게 타요."
    }

    private var greetingDetail: String {
        if !useMode.shows(.hockeyEntries) { return "한 줄 일기와 몸 상태를 남기면 흐름이 보여요." }
        return intro ? "얼음 위에 서기 전에 해 볼 것부터 골라 뒀어요." : "한 줄씩 적다 보면 실력이 늘어요."
    }

    private var shortcutRow: some View {
        HStack(spacing: 10) {
            shortcut("팀", "person.3.fill", "일정·참석·라인업", .team)
            shortcut("뭐 할까", "sparkles", outdoorHint ?? "지금 할 것 추천", .whatNow)
        }
    }

    /// 지역을 고른 사람에게 '뭐 할까' 아래 한마디. 홈 높이를 늘리지 않으려고 있던 글 자리를 쓴다.
    private var outdoorHint: String? {
        guard let r = OutdoorService.shared.reading else { return nil }
        if let dust = r.dust, dust >= .bad { return "미세먼지 \(dust.title)" }
        if case .goOut? = r.outlook { return "나가기 좋은 날이에요" }
        return nil
    }

    private func shortcut(_ title: String, _ icon: String, _ detail: String, _ to: HomeScreen) -> some View {
        Button { homeScreen = to } label: {
            HStack(spacing: 10) {
                AppIcon(icon).font(.title3).foregroundStyle(Theme.accent).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                    Text(detail).font(.caption).foregroundStyle(Theme.inkSecondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                AppIcon("chevron.right").font(.caption).foregroundStyle(Theme.inkTertiary)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityIdentifier("home-\(title.filter { $0 != " " })")   // 식별자는 띄어쓰기와 무관하게 고정("home-뭐할까")
        .accessibilityAddTraits(.isButton)
    }

    /// 처음 한 번 묻는다: 하키 실력(초급·중급·고급) · 하키 배워 보고 싶어요 · 일기·컨디션으로 쓸래요.
    /// 실력을 고르면 기록 입력 방식이 거기에 맞춰지고, 나머지 둘은 쓰는 방식(UseMode)을 바꾼다. 설정에서 언제든 바꾼다.
    @AppStorage(RecordPrefs.levelKey) private var levelRaw = ""
    @AppStorage(RecordPrefs.modeKey) private var modeRaw = RecordMode.auto.rawValue
    /// 기록 방식이 '간단'(레벨에 맞춤이면 초급)이면 홈도 간단히.
    private var simpleHome: Bool {
        RecordMode.isSimpleHome(RecordMode(rawValue: modeRaw) ?? .auto, level: PlayerLevel(rawValue: levelRaw))
    }
    /// 하키 시작한 해(0이면 안 정함).
    @AppStorage(HockeyStart.yearKey) private var startYear = 0
    @ViewBuilder
    private var levelCard: some View {
        if levelRaw.isEmpty && useMode.shows(.levelQuestion) {
            Card {
                CardHeader(title: "마하다를 어떻게 쓸까요?", systemImage: "person.crop.circle.badge.questionmark")
                Text("하키를 하고 있다면 실력을 골라 주세요").font(.subheadline.bold()).foregroundStyle(Theme.title)
                Text("레벨에 따라 입력 칸과 홈 카드가 간단해지거나 자세해져요. 구력은 참고만 하세요. 나중에 설정에서 바꿀 수 있어요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                // 레벨이 4개라 한 줄이면 글자가 잘린다. 두 칸씩 놓는다.
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(PlayerLevel.allCases, id: \.rawValue) { l in
                        Button { levelRaw = l.rawValue } label: {
                            VStack(spacing: 2) {
                                Text(l.title).font(.subheadline.bold())
                                Text(l.yearsText).font(.caption)
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                        }
                        .buttonStyle(.bordered).tint(Theme.accent)
                        .accessibilityLabel("실력 \(l.title)")
                    }
                }
                // 아직 시작 전인 사람도 고를 자리가 있어야 한다(초급은 '1년 미만'이라 이미 타는 사람 말).
                Button {
                    levelRaw = PlayerLevel.starter.rawValue
                    useMode = .prestarter
                } label: {
                    VStack(spacing: 2) {
                        Text("하키 배워 보고 싶어요").font(.subheadline.bold())
                        Text("아직 얼음에 서 본 적 없어요").font(.caption)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.bordered).tint(Theme.neonPink)
                .accessibilityLabel("하키 배워 보고 싶어요, 아직 얼음에 서 본 적 없어요")
                // 하키 없이 하루 일기·몸 상태만 쓰는 사람. 실력은 정하지 않는다(가짜 레벨이 남지 않게).
                Button {
                    useMode = .daily
                } label: {
                    VStack(spacing: 2) {
                        Text("일기·컨디션으로 쓸래요").font(.subheadline.bold())
                        Text("하루 기록과 몸 상태 관리").font(.caption)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.bordered).tint(Theme.mintText)
                .accessibilityLabel("일기·컨디션으로 쓸래요")
            }
        }
    }

    @ViewBuilder
    private func block(_ b: HomeBlock) -> some View {
        switch b {
        case .quest: QuestCard()
        case .goal: goalCard
        case .feedback: feedbackCard
        case .sharpening: sharpeningCard
        case .team: teamCard
        case .recent: recentCard
        }
    }

    // MARK: - 지금 할 일 하나 (시간대·오늘 상태로 고른다)

    private var prompt: HomePrompt? {
        HomePrompt.pick(now: Date(), resting: resting,
                        events: teamEvents.map { .init(title: $0.title, start: $0.at, minutes: $0.minutes, logged: $0.sessionID != nil) },
                        loggedToday: !todaySessions.isEmpty, journaledToday: todayJournal != nil,
                        goal: lastWithGoal?.nextGoal)
    }

    @ViewBuilder
    private var unloggedWorkoutCard: some View {
        if let w = nudge.pending.first {
            // 데일리 기록은 운동을 하키 기록 대신 그날 일기로 남긴다.
            let asHockey = useMode.shows(.workoutAsHockey)
            Card(tint: Theme.neonPink.opacity(0.12)) {
                Label(asHockey ? "\(w.activityName), 기록할까요?" : "\(w.dayWord) 운동, 일기에 남길까요?", icon: "applewatch.radiowaves.left.and.right")
                    .font(.headline).foregroundStyle(Theme.title)
                Text("\(w.summary)\(w.source.isEmpty ? "" : " · \(w.source)")")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                if nudge.pending.count > 1 {
                    Text("기록 안 한 운동이 \(nudge.pending.count - 1)개 더 있어요.").font(.caption).foregroundStyle(Theme.inkSecondary)
                }
                HStack(spacing: 8) {
                    Button { newEntry = asHockey ? .workout(w) : .journal(w.start) } label: {
                        Text(asHockey ? "기록하기" : "일기 쓰기").frame(maxWidth: .infinity, minHeight: Theme.touch)
                    }
                    .buttonStyle(PinkButtonStyle())
                    Button("이 운동은 넘기기") { withAnimation { nudge.skip(w) } }
                        .buttonStyle(.bordered)
                        .frame(minHeight: Theme.touch)
                }
                if nudgeDenied {
                    NotificationDeniedNote()
                } else if !nudgeNotify {
                    Button("다음부터 알림으로 받기") {
                        Task { nudgeNotify = await WorkoutNudgeService.requestPermission(); nudgeDenied = !nudgeNotify }
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("기록 안 된 운동")
        }
    }

    @ViewBuilder
    private var promptCard: some View {
        if let p = prompt {
            Card(tint: p == .resting ? Theme.mintSoft : Theme.neonPink.opacity(0.12)) {
                switch p {
                case .resting:
                    Label("쉬는 중이에요", icon: "moon.zzz.fill").font(.headline).foregroundStyle(Theme.title)
                    Text("연속 기록과 목표는 멈춰 있어요. 돌아오면 이어서 세어요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    Button("쉬는 중 끝내기") { restJSON = RestPrefs.toggled(restJSON) }.buttonStyle(.bordered)
                case .logEvent(let title):
                    Label("\(title) 끝났죠? 바로 남겨요", icon: "pencil.and.list.clipboard").font(.headline).foregroundStyle(Theme.title)
                    Text("시간과 장소는 팀 일정에서 가져와 미리 채워 둘게요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    Button {
                        let kind = teamEvents.first { $0.title == title && $0.sessionID == nil }.flatMap { ActivityType(rawValue: $0.kindRaw) } ?? .regularGame
                        newEntry = .session(kind)
                    } label: { Text("기록하기").frame(maxWidth: .infinity, minHeight: Theme.touch) }
                    .buttonStyle(PinkButtonStyle())
                case .beforeEvent(let title, let at):
                    Label("오늘 \(at.formatted(date: .omitted, time: .shortened)) \(title)", icon: "calendar.badge.clock").font(.headline).foregroundStyle(Theme.title)
                    if let g = lastWithGoal?.nextGoal, !g.isEmpty {
                        Text("오늘 목표: \(g)").font(.subheadline).foregroundStyle(Theme.title)
                    } else {
                        Text("오늘 해볼 거 하나 정해 두면 좋아요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    }
                case .morningGoal(let goal):
                    Label("오늘 해볼 거", icon: "target").font(.headline).foregroundStyle(Theme.title)
                    Text(goal).font(.subheadline).foregroundStyle(Theme.title)
                case .eveningJournal:
                    Label("오늘 어땠어요?", icon: "book.fill").font(.headline).foregroundStyle(Theme.title)
                    Text("한 줄이면 돼요. 내일의 나한테 남기는 거예요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    Button { newEntry = .journal(Date()) } label: { Text("일기 쓰기").frame(maxWidth: .infinity, minHeight: Theme.touch) }
                        .buttonStyle(PinkButtonStyle())
                }
            }
        }
    }

    // MARK: - 오늘 몸 상태(하키 안 탄 날도)

    private var todayCheck: BodyCheck? { checks.first { Calendar.current.isDateInToday($0.day) } }

    @ViewBuilder
    private var bodyCard: some View {
        if ConditionPrefs.isOn(.body) {
            Card {
                Label("오늘 몸 상태", icon: "figure.stand").font(.headline).foregroundStyle(Theme.title)
                BodyCheckRow(value: todayCheck?.value) { v in BodyCheckStore.set(v, context: context) }
                if let r = conditionReading {
                    // 등급만 한 줄. 이유·자세한 건 컨디션 흐름에서(홈이 길어지지 않게).
                    // 컨디션 흐름으로 가는 길은 이 줄 하나(제목 옆 "흐름 보기"와 겹쳐 뺐다).
                    NavigationLink { ConditionView() } label: {
                        HStack(spacing: 6) {
                            Text("이번 주 컨디션").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                            Text(r.grade.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                            Spacer()
                            AppIcon("chevron.right").font(.caption).foregroundStyle(Theme.inkSecondary)
                        }
                        .frame(minHeight: Theme.touch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home-condition-grade")
                }
            }
            .task(id: conditionInputs) {
                let days = await ConditionLoader.days(sessions: sessions, journals: journals, checks: checks, healthOn: healthOn, cycleOn: false)
                conditionReading = ConditionTrack.reading(days, now: Date())
            }
        }
    }

    /// 이번 주 컨디션 등급이 읽는 값. 개수만 보면 기존 기록의 피로도를 고치거나, 컨디션 흐름에서 항목을 끄거나,
    /// 날짜가 바뀌어도 홈 등급이 낡은 채 컨디션 흐름과 달라진다.
    private var conditionInputs: Int {
        var h = Hasher()
        h.combine(Calendar.current.startOfDay(for: Date()))
        h.combine(healthOn)
        for m in [ConditionMetric.sleep, .restingHR, .hrv] { h.combine(ConditionPrefs.isOn(m)) }
        for s in sessions { h.combine(s.startsAt); h.combine(s.fatigue) }
        for b in checks { h.combine(b.day); h.combine(b.value) }
        return h.finalize()
    }

    // MARK: - 오늘 카드의 원 3개

    private var weekCount: Int {
        var cal = Calendar.current; cal.firstWeekday = 2
        guard let w = cal.dateInterval(of: .weekOfYear, for: Date()) else { return 0 }
        return sessions.filter { w.contains($0.startsAt) }.count
    }

    private var todayMood: Int? { todaySessions.compactMap(\.moodAfter).first ?? todayJournal?.mood ?? todayCheck?.value }

    private var rings: some View {
        HStack(spacing: 4) {
            HomeRing(value: todaySessions.isEmpty ? 0 : 1, center: "\(todaySessions.count)", label: "오늘 기록", color: Theme.neonPink)
            HomeRing(value: Double(weekCount) / 2, center: "\(weekCount)/2", label: "이번 주 하키", color: Theme.success)
            HomeRing(value: Double(todayMood ?? 0) / 5, center: todayMood.map(Mood.label) ?? "–", label: "컨디션", color: Theme.warningFill, face: todayMood)
        }
        .padding(.top, 4)
    }

    private var storeWarning: some View {
        Card(tint: Theme.dangerSoft) {
            Label(health.openFailed ? "기록을 불러오지 못했어요. 지금 쓰는 건 앱을 끄면 사라져요. 앱을 다시 켜 보세요."
                                    : "방금 기록을 저장하지 못했어요. 한 번 더 저장해 주세요.",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.title)
        }
    }

    /// 백업 불러오기 결과. 앱을 다시 연 뒤 첫 화면에서 한 번 알리고, 닫으면 사라진다.
    private var restoreNotice: some View {
        Card(tint: health.restoreFailed ? Theme.dangerSoft : Theme.successSoft) {
            HStack(alignment: .top) {
                Label(health.undoFailed ? "불러오기 전 기록을 열지 못해 지금 기록 그대로 두었어요."
                      : health.restoreFailed ? "백업 파일을 불러오지 못해 원래 기록 그대로 두었어요."
                      : health.restoreUndone ? "불러오기 전 기록으로 되돌렸어요. 다시 바꾸려면 설정 › 내 기록 보관에서 되돌리기를 한 번 더 누르세요."
                      : "\(health.restoredFrom?.formatted(date: .long, time: .shortened) ?? "") 백업에서 기록을 불러왔어요.",
                      systemImage: health.restoreFailed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(Theme.title)
                Spacer()
                Button("알림 닫기") { health.restoredFrom = nil; health.restoreFailed = false; health.restoreUndone = false; health.undoFailed = false }
                    .font(.caption)
            }
        }
        .accessibilityIdentifier("restore-notice")
    }

    /// 다음 경기(팀 일정) 히어로. 일정이 없으면 보이지 않는다.
    @ViewBuilder
    private var nextGameHero: some View {
        if let next = teamEvents.first(where: { $0.at >= Calendar.current.startOfDay(for: Date()) }),
           let team = teams.first(where: { $0.id == next.teamID }) {
            let members = TeamStore.members(of: team, context: context)
            let sheet = next.attendance
            let going = sheet.count(.going, among: members.map(\.id)), maybe = sheet.count(.maybe, among: members.map(\.id))
            let unanswered = members.filter { sheet[$0.id] == .unknown }.count
            NavigationLink { TeamEventView(event: next, team: team) } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("다음 경기").font(.system(size: 11, weight: .bold)).tracking(0.6)
                            .padding(.horizontal, 8).padding(.vertical, 4).background(.white.opacity(0.18), in: Capsule())
                        Spacer()
                        Text(next.at.formatted(.dateTime.month(.defaultDigits).day().weekday(.abbreviated).hour().minute())).font(.caption.bold())
                    }
                    .foregroundStyle(.white.opacity(0.9))
                    Text(next.matchTitle(teamName: team.name))
                        .font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                    if !next.rinkName.isEmpty || !next.memo.isEmpty {
                        Label([next.rinkName, next.memo].filter { !$0.isEmpty }.joined(separator: " · "), icon: "mappin")
                            .font(.caption).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    }
                    if !members.isEmpty {
                        HStack(spacing: 6) {
                            pill("참석 \(going)명"); pill("미정 \(maybe)명"); pill("답 없음 \(unanswered)명")
                        }
                    }
                    Text("경기 일정 · 참석 확인 ›").font(.subheadline.bold()).foregroundStyle(Theme.cobalt)
                        .frame(maxWidth: .infinity, minHeight: Theme.touch)
                        .background(.white, in: RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.heroGradient,
                            in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func pill(_ text: String) -> some View {
        Text(text).font(.caption2.bold()).foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 4).background(.white.opacity(0.16), in: Capsule())
    }

    /// 이번 주 하키: 목표 2회 대비 진행 바. 오늘 기록이 있으면 아래에 줄로 보여준다.
    private var weekCard: some View {
        let goal = 2
        return Card {
            HStack {
                Label("이번 주 하키", icon: "target").font(.headline).foregroundStyle(Theme.title)
                Spacer()
                Text("목표 \(goal)회").font(.caption.bold()).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 8).padding(.vertical, 4).background(Theme.cobaltSoft, in: Capsule())
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(weekCount)").font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.title)
                Text("/ \(goal)회").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                Spacer()
                Text("\(min(100, weekCount * 100 / goal))% 달성").font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            ProgressView(value: Double(min(weekCount, goal)), total: Double(goal)).tint(weekCount >= goal ? Theme.success : Theme.cobalt)
            Text(weekCount >= goal ? "이번 주 목표 달성! 더 타면 보너스예요." : (weekCount == goal - 1 ? "한 번만 더 타면 주간 목표 달성이에요." : "매주 꾸준히 타는 게 제일 어려워요. 일단 한 번부터요."))
                .font(.caption).foregroundStyle(Theme.inkSecondary)
            if !todaySessions.isEmpty {
                Divider()
                ForEach(todaySessions) { s in
                    NavigationLink { SessionDetailView(session: s) } label: {
                        HStack {
                            AppIcon(s.type.systemImage).foregroundStyle(Theme.accent)
                            Text("오늘 \(s.startsAt.timeTitle) \(s.title)").font(.subheadline).foregroundStyle(Theme.title)
                            Spacer()
                            AppIcon("chevron.right").font(.caption).foregroundStyle(Theme.inkTertiary)
                        }
                        .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var todayCard: some View {
        Card(tint: Theme.cobalt) {
            Text(Date().formatted(.dateTime.month().day().weekday(.wide)))
                .font(.subheadline).foregroundStyle(.white.opacity(0.8))
            if todaySessions.isEmpty && todayJournal == nil {
                Text("오늘은 아직 기록이 없어요.").font(.title3.bold()).foregroundStyle(.white)
                Text("수업 끝나고 10분 안에 남겨 보세요. 잊어버리기 전에요.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.85))
            } else {
                Text(todaySessions.isEmpty ? "오늘은 하키 기록이 없어요 · 일기 1개" : "오늘 하키 \(todaySessions.count)번\(todayJournal == nil ? "" : " · 일기 1개")")
                    .font(.title3.bold()).foregroundStyle(.white)
                ForEach(todaySessions) { s in
                    NavigationLink { SessionDetailView(session: s) } label: {
                        HStack {
                            AppIcon(s.type.systemImage)
                            Text("\(s.startsAt.timeTitle) \(s.title)")
                            Spacer()
                            AppIcon("chevron.right").font(.caption)
                        }
                        .foregroundStyle(.white)
                        .frame(minHeight: 32)
                    }
                }
            }
            rings
            Text("이번 주는 두 번 타면 원이 다 차요.").font(.caption).foregroundStyle(.white.opacity(0.7))
        }
    }

    private var quickButtons: some View {
        // 레벨마다 순서가 다르다: 초급·중급은 기록·드릴이 앞, 고급 이상은 경기 리뷰·점수판이 앞(LevelHome).
        HStack(spacing: 8) {
            ForEach(LevelHome.quickOrder(PlayerLevel(rawValue: levelRaw)), id: \.self) { q in quickAction(q) }
        }
    }

    @ViewBuilder
    private func quickAction(_ q: LevelHome.Quick) -> some View {
        switch q {
        case .record:
            // 수업·자유 연습·게임 모두 여기서 적는다(기록 화면에서 종류를 고른다). 처음 종류는 가장 최근에 적은 것.
            QuickAction(title: "하키 기록", systemImage: "square.and.pencil", bubble: Theme.stickers[3]) { newEntry = .session(sessions.first?.type ?? .lesson) }
        case .game:
            QuickAction(title: "경기 리뷰", systemImage: "trophy.fill", bubble: Theme.stickers[1]) { newEntry = .session(.regularGame) }
        case .journal:
            QuickAction(title: "하루 일기", systemImage: "book.fill", bubble: Theme.stickers[0]) {
                if let todayJournal {
                    editingJournal = todayJournal
                } else {
                    newEntry = .journal(Date())
                }
            }
        case .drill:
            QuickAction(title: "드릴 시작", systemImage: "bolt.fill", bubble: Theme.stickers[2]) { newEntry = .practice }
        case .scoreboard:
            QuickAction(title: "점수판", systemImage: "sportscourt", bubble: Theme.stickers[4]) { newEntry = .scoreboard(nil) }
        }
    }

    @State private var editingJournal: DailyJournal?

    private func quick(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                AppIcon(icon).font(.title2)
                Text(title).font(.footnote.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .foregroundStyle(Theme.title)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).stroke(Theme.cobaltSoft, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var goalCard: some View {
        // 맨 위 안내 카드가 이미 목표를 보여주면 아래 목표 카드는 숨긴다(같은 말 두 번).
        let promptShowsGoal: Bool = {
            switch prompt { case .morningGoal?, .beforeEvent?: return true; default: return false }
        }()
        if let s = lastWithGoal, !resting, !promptShowsGoal {
            Card {
                CardHeader(title: "다음 목표", systemImage: "target", trailing: s.startsAt.dayTitle)
                Text(s.nextGoal).font(.body).foregroundStyle(Theme.title)
                Button { restJSON = RestPrefs.toggled(restJSON) } label: {
                    Label("쉬는 중으로 바꾸기 (비시즌·부상)", icon: "moon.zzz").font(.caption)
                }
                .buttonStyle(.borderless).foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private var feedbackCard: some View {
        if let lesson = lastLesson, !(lesson.coachNotes.isEmpty && lesson.learnings.allSatisfy { $0.feedback.isEmpty }) {
            Card {
                CardHeader(title: "최근 피드백", systemImage: "quote.bubble", trailing: lesson.startsAt.dayTitle)
                if !lesson.coachNotes.isEmpty { Text(lesson.coachNotes).font(.subheadline) }
                ForEach(lesson.learnings.filter { !$0.feedback.isEmpty }) { l in
                    Text("• \(l.skill?.name ?? ""): \(l.feedback)").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private var sharpeningCard: some View {
        let due = runners.filter { $0.retiredAt == nil && DiaryStore.needsCheck($0, context: context) }
        let worn = runners.filter(\.needsReplacement)
        if skates.isEmpty {
            Card(tint: Theme.iceBlue) {
                CardHeader(title: "장비 점검", systemImage: "shoeprints.fill")
                Text("락커에 스케이트를 넣어 두면 연마한 뒤 얼마나 탔는지 알 수 있어요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                Button { jumper?.go(.tab(.locker)) } label: {
                    Label("락커로 가기", icon: "arrow.right").font(.subheadline.bold())
                }
                .buttonStyle(.bordered).tint(Theme.accent)
            }
        } else if !due.isEmpty || !worn.isEmpty {
            Card(tint: Theme.iceBlue) {
                CardHeader(title: "날 갈 때 됐나 볼까요?", systemImage: "wrench.and.screwdriver.fill")
                ForEach(worn) { r in
                    Text("러너 \(r.name): \(r.lifeSummary). 날을 바꿀 때가 됐어요.").font(.subheadline)
                }
                ForEach(due) { r in
                    Text("러너 \(r.name): \(DiaryStore.sharpeningSummary(r, context: context)). 정해 둔 만큼 탔어요.")
                        .font(.subheadline)
                }
                Text("엣지가 밀리지 않으면 더 타도 돼요. 기준은 락커에서 바꿀 수 있어요.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                Button { jumper?.go(.tab(.locker)) } label: {
                    Label("락커에서 보기", icon: "arrow.right").font(.subheadline.bold())
                }
                .buttonStyle(.bordered).tint(Theme.accent)
            }
        }
    }

    /// 우리 팀: 다음 일정 하나. 팀이 없으면 만들기 안내.
    @ViewBuilder
    private var teamCard: some View {
        let next = teamEvents.first { $0.at >= Calendar.current.startOfDay(for: Date()) }
        NavigationLink { TeamView() } label: {
            Card {
                // 팀이 여럿이면 다음 일정이 속한 팀 이름을 적는다.
                CardHeader(title: next.flatMap { n in teams.first { $0.id == n.teamID } }?.name ?? (teams.count == 1 ? teams[0].name : "우리 팀"), systemImage: "person.3.fill",
                           trailing: next.map { $0.at.formatted(.dateTime.month().day().weekday(.abbreviated)) })
                if let next {
                    Text("\(next.matchTitle(teamName: teams.first { $0.id == next.teamID }?.name ?? "우리 팀")) · \(next.at.formatted(.dateTime.hour().minute()))\(next.rinkName.isEmpty ? "" : " · \(next.rinkName)")")
                        .font(.subheadline).foregroundStyle(Theme.title)
                } else if teams.isEmpty {
                    Text("팀 일정·참석·라인업을 정리하고 카톡에 올려 보세요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                } else {
                    Text("다음 일정이 없어요. 하나 넣어 볼까요?").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var recentCard: some View {
        let recent = sessions.filter { !Calendar.current.isDateInToday($0.startsAt) }.prefix(5)
        if !recent.isEmpty {
            Card {
                CardHeader(title: "최근 기록", systemImage: "clock.arrow.circlepath")
                ForEach(Array(recent)) { s in
                    NavigationLink { SessionDetailView(session: s) } label: { SessionRow(session: s) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

/// 기록 템플릿 목록(설정 > 나). 만들기는 기록 상세의 '템플릿으로 저장'에서 한다.
struct RecordTemplatesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \RecordTemplate.createdAt) private var templates: [RecordTemplate]

    var body: some View {
        List {
            if templates.isEmpty {
                Text("아직 템플릿이 없어요. 기록을 열고 아래의 '템플릿으로 저장'을 누르면 여기에 생겨요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
            if !templates.isEmpty {
                // 줄을 눌러도 아무 일이 없어 헷갈렸다. 어디서 쓰는지 먼저 적는다.
                Text("기록 화면 위쪽 '템플릿으로 채우기'에서 골라 써요. 왼쪽으로 밀면 지워요.")
                    .font(.footnote).foregroundStyle(Theme.inkSecondary)
            }
            ForEach(templates) { t in
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(.subheadline.bold()).foregroundStyle(Theme.title)
                    Text(t.summary).font(.caption).foregroundStyle(Theme.inkSecondary)
                }
            }
            .onDelete { idx in
                for i in idx { context.delete(templates[i]) }
                context.saveOrReport()
            }
        }
        .navigationTitle("기록 템플릿")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if !templates.isEmpty { EditButton() } }
    }
}

/// 설정 (홈 아바타). 개인정보 원칙과 앱 정보.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(RestPrefs.key) private var restJSON = "[]"
    @AppStorage(TeamReminder.enabledKey) private var teamReminder = false
    @AppStorage(RecordReminderService.enabledKey) private var recordReminder = false
    @AppStorage(CareReminderService.enabledKey) private var careReminder = false
    @AppStorage(CycleFeature.key) private var cycleFeatureRaw = ""
    @AppStorage(HealthPrefs.cycleKey) private var cycleEnabled = false
    @AppStorage(HealthPrefs.enabledKey) private var healthOn = false
    @State private var reminderDenied = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(RecordPrefs.levelKey) private var levelRaw = ""
    @AppStorage(RecordPrefs.modeKey) private var modeRaw = RecordMode.auto.rawValue
    @Environment(\.modelContext) private var context
    @State private var showingStorageDetail = false
    @AppStorage(MyPrefs.nicknameKey) private var nickname = ""
    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    @AppStorage(HockeyStart.yearKey) private var startYear = 0
    @AppStorage(PlayFrequency.key) private var frequencyRaw = ""
    // 백업 파일
    @State private var backupFile: URL?
    @State private var backupSummary = ""
    @State private var backupBusy = false
    @State private var backupError: String?
    @State private var pickingBackup = false
    @State private var pickedBackup: URL?
    @State private var pickedManifest: BackupArchive.Manifest?
    @State private var restorePending = BackupService.restore.hasPending
    @State private var undoPending = BackupService.restore.hasPendingUndo
    @State private var confirmingUndo = false
    /// 데일리 기록의 '나' 탭에 그대로 띄울 때. 탭 첫 화면이라 '닫기'가 없다.
    private let inTab: Bool

    init(inTab: Bool = false) { self.inTab = inTab }

    /// 안내 한 줄: 아이콘 + 굵은 한마디 + 짧은 설명.
    private func fact(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            AppIcon(icon).font(.body).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                Text(detail).font(.caption).foregroundStyle(Theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// 기록은 이 아이폰에만 있어서 앱을 지우거나 새 폰으로 옮기면 사라졌다. 파일 한 개로 옮긴다.
    @ViewBuilder
    private var backupRows: some View {
        Button {
            backupBusy = true; backupError = nil; backupFile = nil
            Task { @MainActor in
                do {
                    // 사본 뜨기·사진 복사는 메인 밖에서(사진이 많으면 몇 초 걸려 화면이 멈췄다).
                    let (file, m) = try await BackupService.makeBackupInBackground(container: context.container)
                    backupFile = file
                    backupSummary = BackupService.countsText(m.counts)
                } catch { backupError = BackupService.message(for: error) }
                backupBusy = false
            }
        } label: {
            fact("arrow.down.doc.fill", "기록 백업 파일 만들기", "기록·사진·고른 설정을 파일 한 개로 만듭니다.")
        }
        .disabled(backupBusy)
        .accessibilityIdentifier("backup-make")
        if backupBusy { ProgressView("백업 파일 만드는 중…").font(.caption) }
        if let backupFile {
            ShareLink(item: backupFile) { Label("백업 파일 저장하기 (\(backupSummary))", icon: "square.and.arrow.up") }
                .accessibilityIdentifier("backup-share")
            Text("파일 앱의 iCloud Drive나 컴퓨터처럼 이 아이폰 밖에 저장해야 폰을 바꿔도 남아요.")
                .font(.caption).foregroundStyle(Theme.inkSecondary)
        }
        Button { pickingBackup = true } label: {
            fact("arrow.up.doc.fill", "백업 파일에서 기록 불러오기", "지금 기록을 백업 내용으로 바꿉니다. 바꾸기 전 기록은 한 벌 남겨 둡니다.")
        }
        .accessibilityIdentifier("backup-restore")
        if restorePending {
            Text("불러오기를 예약했어요. 앱을 완전히 닫았다가 다시 열면 끝나요. 그 전에 새로 적은 기록은 불러온 기록에 들어가지 않아요.")
                .font(.caption).foregroundStyle(Theme.title)
                .accessibilityIdentifier("restore-pending")
            Button("불러오기 예약 취소", role: .destructive) {
                try? BackupService.restore.cancelPending()
                restorePending = BackupService.restore.hasPending
            }
        }
        // 불러온 뒤 마음이 바뀌면: 불러오기 전 기록 한 벌로 돌아간다(되돌리기도 다시 되돌릴 수 있다).
        if BackupService.restore.canUndo && !restorePending && !undoPending {
            Button { confirmingUndo = true } label: {
                fact("arrow.uturn.backward.circle.fill", "불러오기 전 기록으로 되돌리기", "백업을 불러오기 직전의 기록·설정으로 돌아갑니다.")
            }
            .accessibilityIdentifier("restore-undo")
        }
        if undoPending {
            Text("되돌리기를 예약했어요. 앱을 완전히 닫았다가 다시 열면 끝나요. 그 전에 새로 적은 기록은 되돌린 기록에 들어가지 않아요.")
                .font(.caption).foregroundStyle(Theme.title)
                .accessibilityIdentifier("undo-pending")
            Button("되돌리기 예약 취소", role: .destructive) {
                try? BackupService.restore.cancelUndo()
                undoPending = BackupService.restore.hasPendingUndo
            }
        }
        if let backupError {
            Text(backupError).font(.caption).foregroundStyle(.red).accessibilityIdentifier("backup-error")
        }
    }

    var body: some View {
        List {
            // 언제든 바꿀 수 있게 맨 위에. 바꿔도 보이는 것만 달라지고 기록은 그대로다.
            Section {
                Picker("마하다 쓰는 방식", selection: $useMode) {
                    ForEach(UseMode.allCases, id: \.self) { m in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                            Text(m.detail).font(.caption).foregroundStyle(Theme.inkSecondary)
                        }
                        .tag(m)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("마하다 쓰는 방식")
            } footer: {
                Text("모드를 바꿔도 기록은 지워지지 않아요.")
            }
            Section {
                TextField("닉네임 (예: 하키왕)", text: Binding(get: { nickname }, set: { nickname = MyPrefs.clean($0) }))
                    .accessibilityIdentifier("닉네임")
                NavigationLink { RecordTemplatesView() } label: {
                    fact("square.on.square", "기록 템플릿", "자주 적는 기록의 종류·시간·장소를 저장해 둡니다.")
                }
            } header: {
                Text("나")
            } footer: {
                Text("홈 인사말에 나옵니다. 이 아이폰에만 저장됩니다.")
            }
            // 처음 설치 때 고른 답을 바꾸는 자리. 끄면 생리 기간 같이 보기도 함께 꺼진다.
            Section("보이는 칸") {
                // 숨기기는 보이는 것만 바꾼다. '같이 보기' 동의는 남겨서 다시 켜면 전처럼 보인다(빌드 141 제보).
                Toggle(isOn: Binding(get: { CycleFeature(raw: cycleFeatureRaw).isVisible }, set: { on in
                    let next = CycleFeature.toggled(on: on, consent: cycleEnabled)
                    cycleFeatureRaw = next.raw; cycleEnabled = next.consent
                })) { fact("drop.fill", "생리 주기 칸 보이기", "끄면 컨디션·건강·성장 화면에서 생리 주기 칸이 모두 사라집니다.") }
                .accessibilityIdentifier("cycle-feature")
                // 켠 자리에서 바로 다음 할 일: 칸만 보여서는 기록이 안 나온다(같이 보기를 켜야 건강 앱에서 읽는다).
                if CycleFeature(raw: cycleFeatureRaw).isVisible {
                    if healthOn {
                        CycleConsentToggle()
                    } else {
                        Text("Apple 건강을 연결하면 '생리 기간 같이 보기'를 켤 수 있어요. 켜면 컨디션 그래프에서 '생리 기간 보기'를 눌러 볼 수 있어요.")
                            .font(.caption).foregroundStyle(Theme.inkSecondary)
                    }
                }
            }
            if useMode.shows(.hockeyEntries) {
            // 첫 화면에서 고른 답(언제 시작·얼마나 자주)을 고치는 자리. 저장만 하고 못 고치면 잘못 누른 답이 그대로 남는다.
            Section {
                Picker("하키 시작한 해", selection: $startYear) {
                    Text("정하지 않음").tag(0)
                    let thisYear = Calendar.current.component(.year, from: Date())
                    ForEach((0...30).map { thisYear - $0 }, id: \.self) { y in Text("\(String(y))년").tag(y) }
                }
                Picker("하키 하는 횟수", selection: $frequencyRaw) {
                    Text("정하지 않음").tag("")
                    ForEach(PlayFrequency.allCases, id: \.rawValue) { f in Text(f.title).tag(f.rawValue) }
                }
            } header: {
                Text("나의 하키")
            } footer: {
                Text((startYear > 0 ? HockeyStart.careerText(startYear: startYear) + ". " : "")
                     + "하키 하는 횟수에 맞춰 이달 퀘스트 목표가 정해집니다. 퀘스트에서 직접 바꾸면 그 값이 우선입니다.")
            }
            Section {
                Picker("실력 레벨", selection: $levelRaw) {
                    Text("정하지 않음").tag("")
                    ForEach(PlayerLevel.allCases, id: \.rawValue) { l in Text("\(l.title) · \(l.yearsText)").tag(l.rawValue) }
                }
                Picker("입력 방식", selection: $modeRaw) {
                    ForEach(RecordMode.allCases, id: \.rawValue) { m in Text(m.title).tag(m.rawValue) }
                }
            } header: {
                Text("기록 방식")
            } footer: {
                Text(RecordPrefs.settingsSummary())
            }
            }
            Section("연결") {
                NavigationLink { HealthConnectView() } label: {
                    fact("heart.text.square.fill", "Apple 건강", "수면·심박·운동을 기록 옆에 보여 줍니다. 가민 기록도 건강 앱을 거치면 볼 수 있습니다.")
                }
            }
            // 스위치 설명은 스위치 바로 아래 한 줄로 둔다(아래 문단으로 떼어 두면 어느 스위치 얘기인지 찾아 읽어야 한다).
            Section("쉼·알림") {
                Toggle(isOn: Binding(get: { RestPrefs.isResting(restJSON) }, set: { _ in restJSON = RestPrefs.toggled(restJSON) })) {
                    fact("moon.zzz.fill", "쉬는 중", "켜 두면 주간 연속 기록이 끊기지 않습니다.")
                }
                Toggle(isOn: Binding(get: { teamReminder }, set: { on in
                    Task { @MainActor in
                        teamReminder = on ? await TeamReminder.requestPermission() : false
                        reminderDenied = on && !teamReminder
                        await TeamReminder.reschedule(context)
                    }
                })) { fact("bell.badge", "팀 경기 이틀 전 알림", "참석을 안 정한 사람이 있을 때만 울립니다.") }
                Toggle(isOn: Binding(get: { recordReminder }, set: { on in
                    Task { @MainActor in
                        recordReminder = on ? await RecordReminderService.requestPermission() : false
                        reminderDenied = on && !recordReminder
                        await RecordReminderService.reschedule(context)
                    }
                })) { fact("bell.and.waves.left.and.right", "운동 끝나면 기록 알림", "팀 일정이 끝나고 30분 뒤, 평소 타는 요일 밤에 아직 기록이 없으면 한 번 묻습니다. 가민은 Garmin Connect를 열어야 운동이 넘어옵니다.") }
                Toggle(isOn: Binding(get: { careReminder }, set: { on in
                    Task { @MainActor in
                        careReminder = on ? await RecordReminderService.requestPermission() : false
                        reminderDenied = on && !careReminder
                        await CareReminderService.reschedule(context)
                    }
                })) { fact("figure.stand", "타러 가기 전 챙김 알림", "팀 일정이나 평소 타는 시간 두 시간 전에 먹을 것과 물을 챙기라고 알립니다. 하루 한 번까지만, 아침 8시 전에는 울리지 않습니다.") }
                if reminderDenied { NotificationDeniedNote() }
            }
            // 한눈에 볼 세 가지만 먼저, 나머지 안내는 '자세히'로 접는다. 내용은 빼지 않는다.
            Section("내 기록 보관") {
                fact("iphone", "이 아이폰에만 저장", "서버나 iCloud로 보내지 않습니다.")
                fact("heart.text.square", "건강·AI는 켰을 때만", "읽은 건강 값은 따로 저장하지 않습니다.")
                fact("photo", "사진은 고른 것만", "복사해 두고 위치 정보는 지웁니다.")
                backupRows
                DisclosureGroup("자세히", isExpanded: $showingStorageDetail) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("• 백업 파일은 직접 고른 곳(파일 앱·에어드롭 등)에만 저장됩니다. 건강 앱·알림 권한은 새 아이폰에서 다시 켜 주세요.")
                        Text("• 링크장 검색어는 Apple 지도로 전달됩니다.")
                        Text("• 날씨·미세먼지는 지역을 골랐을 때만 전국 값을 통째로 받습니다. 고른 지역은 보내지 않습니다.")
                        Text("• AI 요약은 아이폰 안에서 하키 기록만 사용합니다.")
                        Text("• Apple Watch로 잰 운동은 건강 앱에도 저장됩니다.")
                        Text("• 일기는 '시즌 리포트에 이 일기 싣기'를 켠 것만 시즌 리포트에 한 줄 들어갑니다. 내용을 따로 분석하지 않습니다.")
                        Text("• 분석은 내 기록의 흐름만 보여 줍니다. 의료 조언이나 실력 예측은 하지 않습니다.")
                    }
                    .font(.footnote).foregroundStyle(Theme.inkSecondary)
                }
                .font(.subheadline)
            }
            Section("도움말") {
                NavigationLink { HelpView() } label: { Label("마하다 사용법", icon: "questionmark.circle") }
            }
            Section("앱 정보") {
                HStack {
                    Text("버전")
                    Spacer()
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-")
                        .foregroundStyle(Theme.inkSecondary)
                }
                Link(destination: URL(string: "https://alexalim.github.io/hockey-diary/")!) { Label("개인정보 처리방침", icon: "lock.fill") }
                Link(destination: URL(string: "mailto:esl2dev@gmail.com")!) { Label("문의하기", icon: "envelope.fill") }
            }
        }
        .navigationTitle("설정")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $pickingBackup, allowedContentTypes: [.data]) { result in
            backupError = nil
            do {
                let (local, m) = try BackupService.inspect(picked: try result.get())
                pickedBackup = local; pickedManifest = m
            } catch { backupError = BackupService.message(for: error) }
        }
        .alert("이 백업으로 바꿀까요?", isPresented: Binding(get: { pickedManifest != nil }, set: { if !$0 { pickedManifest = nil } })) {
            Button("백업으로 바꾸기") {
                guard let url = pickedBackup else { return }
                do { try BackupService.stage(url); restorePending = true } catch { backupError = BackupService.message(for: error) }
                undoPending = BackupService.restore.hasPendingUndo   // 백업을 고르면 되돌리기 예약은 취소된다
                pickedBackup = nil
            }
            Button("취소", role: .cancel) { pickedBackup = nil }
        } message: {
            if let m = pickedManifest {
                Text("\(m.createdAt.formatted(date: .long, time: .shortened)) 백업 · \(BackupService.countsText(m.counts))\n\n"
                     + "지금 기록(\(BackupService.countsText(BackupService.counts(context))))은 이 백업으로 바뀌어요. 바꾸기 전 기록은 아이폰 안에 한 벌 남겨 둡니다.")
            }
        }
        .alert("불러오기 전 기록으로 되돌릴까요?", isPresented: $confirmingUndo) {
            Button("되돌리기") {
                do { try BackupService.restore.stageUndo() } catch { backupError = BackupService.message(for: error) }
                undoPending = BackupService.restore.hasPendingUndo
                restorePending = BackupService.restore.hasPending
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("지금 기록(\(BackupService.countsText(BackupService.counts(context))))은 아이폰 안에 한 벌 남겨 두고, 백업을 불러오기 직전의 기록·설정으로 돌아가요. 앱을 완전히 닫았다가 다시 열면 바뀌어요.")
        }
        .toolbar { if !inTab { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } } }
        // 아이폰 설정에서 알림을 끄면 스위치는 켜진 채 알림만 안 왔다. 화면이 보일 때·앞으로 올 때 다시 본다.
        .task(id: scenePhase) {
            if scenePhase == .active { reminderDenied = await NotificationAuth.deniedNote(current: reminderDenied, toggleOn: teamReminder || careReminder) }
        }
    }
}
