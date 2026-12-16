import SwiftUI
import SwiftData
import HockeyCore

/// 전체 화면 점수판을 띄울 때 넘기는 값.
struct ScoreCover: Identifiable {
    let id = UUID()
    var eventID: UUID?
}

/// 무엇을 새로 기록할지.
enum NewEntry: Identifiable, Hashable {
    /// 날짜가 nil이면 방금 끝난 운동(시간을 미리 채운다). 달력에서 고른 날이면 그 날짜.
    case session(ActivityType, Date? = nil)
    case journal(Date)
    case practice
    /// 건강 앱에 있는데 아직 기록 안 한 운동(알림·홈 카드).
    case workout(UnloggedWorkout)
    /// 팀 일정으로 기록 쓰기(상대·링크장·시간을 채우고 저장하면 일정과 잇는다).
    case event(UUID)
    /// 경기 점수판(팀 일정에서 열면 그 일정).
    case scoreboard(UUID?)
    /// 점수판을 끝낸 결과로 경기 리뷰 쓰기.
    case scoreResult(Scoreboard)
    /// 입문: 처음 얼음에 선 날 기록(짧은 질문 몇 개).
    case firstSkate

    var id: String {
        switch self {
        case .session(let t, let d): return "session-\(t.rawValue)-\(d?.timeIntervalSince1970 ?? 0)"
        case .journal(let d): return "journal-\(d.timeIntervalSince1970)"
        case .practice: return "practice"
        case .workout(let w): return "workout-\(w.id)"
        case .event(let id): return "event-\(id)"
        case .scoreboard(let id): return "scoreboard-\(id?.uuidString ?? "")"
        case .scoreResult(let b): return "score-result-\(b.startedAt.timeIntervalSince1970)"
        case .firstSkate: return "first-skate"
        }
    }
}

/// 하단 탭 5개: 기록 · 훈련 · 홈(가운데 큰 버튼) · 성장 · 락커. 시작 화면은 홈.
/// 데일리 기록 모드(UseMode.daily)에서는 훈련 자리에 컨디션, 락커 자리에 나(설정)가 온다. 어느 탭을 둘지는 UseMode 표가 정한다.
/// 팀과 뭐할까는 홈에서 들어간다(홈의 바로가기, 다음 경기 카드, 훈련 > 경기의 팀 일정).
/// 훈련은 연습·경기·드릴 세 갈래. 규칙·전술·링크장은 드릴 갈래의 '하키 아카데미'에 있다. 어디서나 상단 (+)로 새 기록을 시작한다.
struct RootView: View {
    enum Tab: Hashable, CaseIterable {
        case record, practice, condition, home, growth, locker, me

        var title: String {
            switch self {
            case .home: return "홈"
            case .record: return "기록"
            case .practice: return "훈련"
            case .condition: return "컨디션"
            case .growth: return "성장"
            case .locker: return "락커"
            case .me: return "나"
            }
        }

        /// 이 탭을 둘지 정하는 기능. nil이면 모든 모드에 있다.
        var feature: UseMode.Feature? {
            switch self {
            case .practice: return .trainingTab
            case .condition: return .conditionTab
            case .locker: return .lockerTab
            case .me: return .meTab
            case .record, .home, .growth: return nil
            }
        }

        /// 이 모드의 하단 탭(왼쪽부터). 홈은 늘 가운데.
        static func tabs(for mode: UseMode) -> [Tab] {
            allCases.filter { t in t.feature.map { mode.shows($0) } ?? true }
        }

        var symbol: String {
            switch self {
            case .home: return "house.fill"
            case .record: return "calendar"
            case .practice: return "figure.hockey"
            case .growth: return "chart.bar.xaxis"
            case .locker: return "door.left.hand.closed"
            case .condition: return "waveform.path.ecg"
            case .me: return "person.crop.circle"
            }
        }
    }

    @State private var tab: Tab = .home
    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    /// 쉬는 중을 켜고 끄면 예약해 둔 알림을 다시 짠다.
    @AppStorage(RestPrefs.key) private var restJSON = "[]"
    private var tabs: [Tab] { Tab.tabs(for: useMode) }
    /// 지금 모드에 없는 탭으로 가라고 하면 홈으로 간다(예: 데일리 기록에서 '락커로 가기').
    private func available(_ t: Tab) -> Tab { tabs.contains(t) ? t : .home }
    /// 지금 탭을 한 번 더 누르면 그 탭을 첫 화면으로 되돌린다(iOS 기본 탭 동작). 스택을 새로 만들어 비운다.
    @State private var resets: [Tab: Int] = [:]

    /// 안내문의 '바로 가기'. 열려 있던 기록 시트는 닫고, 시트를 다시 열어야 하면 닫히는 시간을 조금 기다린다.
    private func handle(_ jump: AppJump) {
        let hadSheet = newEntry != nil || scoreCover != nil
        newEntry = nil
        scoreCover = nil
        let wait: TimeInterval = hadSheet ? 0.45 : 0
        // 점수판은 시트가 아니라 전체 화면으로 띄운다(가로로 돌릴 수 있게).
        if case .entry(.scoreboard(let id)) = jump {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { scoreCover = ScoreCover(eventID: id) }
            return
        }
        switch jump {
        // 바로 가기는 그 탭의 첫 화면으로 간다. 전에 밀어 들어간 화면이 남아 있으면 요청한 화면이 그 밑에 가려졌다.
        case .tab(let want):
            let t = available(want)
            resets[t, default: 0] += 1
            tab = t
        case .training(let b):
            guard tabs.contains(.practice) else { tab = .home; return }
            resets[.practice, default: 0] += 1
            tab = .practice
            // 스택을 새로 만든 다음에 갈래를 건넨다. 같이 넣으면 사라지는 옛 훈련 화면이 먼저 받아 지워 버려,
            // 훈련 탭 안의 '드릴로 가기'가 아무 반응 없었다(새 화면은 '연습' 그대로).
            DispatchQueue.main.async { jumper.pendingBranch = b }
        case .entry(let e):
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { newEntry = e }
        case .recordFor(let at):
            let e = entry(for: at)
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { newEntry = e }
        case .homeScreen(let d):
            tab = .home
            jumper.pendingHome = d
        case .recordDay(let d):
            resets[.record, default: 0] += 1
            tab = .record
            // 갈래 넘기기와 같은 이유로 스택을 새로 만든 다음에 건넨다.
            DispatchQueue.main.async { jumper.pendingDay = d }
        case .settings:
            // 데일리 기록은 설정이 '나' 탭에 있다.
            if tabs.contains(.me) { resets[.me, default: 0] += 1; tab = .me; return }
            tab = .home
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { jumper.pendingSettings = true }
        }
    }
    /// 평소 타는 날 기록 알림(일정 없음)을 눌렀을 때 열 기록. 홈으로만 보내면 누른 게 무시된 듯했다(빌드 152 제보).
    private func entry(for at: Date) -> NewEntry {
        let cal = Calendar.current
        if let w = nudge.pending.first(where: { cal.isDate($0.start, inSameDayAs: at) }) {
            return useMode.shows(.workoutAsHockey) ? .workout(w) : .journal(w.start)
        }
        guard useMode.shows(.hockeyEntries) else { return .journal(at) }
        // 오늘이면 '방금 끝난 운동'처럼 시간을 채우고, 지난 날이면 그 날짜로.
        return .session(lastType, cal.isDateInToday(at) ? nil : at)
    }

    @State private var newEntry: NewEntry?
    /// 경기 점수판(전체 화면). 시트 안에서는 화면을 가로로 돌리면 내용이 세로인 채 반만 그려졌다(빌드 84).
    @State private var scoreCover: ScoreCover?
    @State private var showingQuickMenu = false
    @State private var showingInbox = false
    @State private var jumper = AppJumper()
    @State private var nudge = WorkoutNudgeService.shared
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    /// 운동만으로는 수업인지 경기인지 모른다. 가장 최근에 적은 종류로 시작하고 사용자가 바꾼다.
    private var lastType: ActivityType { sessions.first?.type ?? .freePractice }
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // TabView(UIKit 탭 컨트롤러)는 바깥에서 건 안전영역 여백을 탭 안의 스크롤에 전해 주지 않아
        // 마지막 줄이 하단 바에 가려졌다. 그래서 TabView 대신 탭마다 스택을 겹쳐 두고 고른 것만 보여준다.
        // 숨은 스택도 살아 있어 각 탭의 스크롤 위치·밀어 들어간 화면이 유지된다(TabView와 같은 동작).
        ZStack {
            // 모드에 없는 탭은 만들지 않는다(숨은 스택도 살아 있어 컨디션 화면이 건강 값을 읽는 등 일을 한다).
            stack(.record) { DiaryView(newEntry: $newEntry) }
            if tabs.contains(.practice) { stack(.practice) { TrainingView(newEntry: $newEntry) } }
            if tabs.contains(.condition) { stack(.condition) { ConditionView() } }
            stack(.home) { HomeView(newEntry: $newEntry) }
            stack(.growth) { GrowthView() }
            if tabs.contains(.locker) { stack(.locker) { LockerView() } }
            if tabs.contains(.me) { stack(.me) { SettingsView(inTab: true) } }
        }
        // 바는 안전영역 삽입으로 놓되, 스크롤 내용의 아래 여백은 contentMargins로 따로 준다.
        // (iOS 26 시뮬레이터 측정: 안전영역 삽입만으로는 NavigationStack 안의 ScrollView·List 내용 여백이 늘지 않았다.)
        .safeAreaInset(edge: .bottom, spacing: 0) { MahadaTabBar(selection: $tab, tabs: tabs) { resets[$0, default: 0] += 1 } }
        // 모드를 바꿔 지금 탭이 사라지면 홈으로. 기록은 그대로고 보이는 것만 바뀐다.
        .onChange(of: useMode) { _, _ in
            if !tabs.contains(tab) { tab = .home }
            nudge.recheck()   // 데일리 기록은 그날 일기가 있으면 묻지 않으므로 다시 맞춘다
            WidgetBridge.refresh(context)   // 위젯 제목·주간 칸이 모드를 따른다
            Task { await CareReminderService.reschedule(context) }   // 데일리 기록에선 타러 가라는 말을 하지 않는다
        }
        .contentMargins(.bottom, MahadaTabBar.height, for: .scrollContent)
        .contentMargins(.bottom, MahadaTabBar.height, for: .scrollIndicators)
        .environment(jumper)
        .onChange(of: jumper.request) { _, r in if let r { handle(r); jumper.request = nil } }
        // 달 배지는 퀘스트·사물함을 안 열어도 앱을 켤 때·앞으로 올 때 준다(안 열고 달을 넘기면 지난달 배지를 놓쳤다).
        .task(id: restJSON) { await TeamReminder.reschedule(context); await RecordReminderService.reschedule(context); await CareReminderService.reschedule(context); WidgetBridge.refresh(context); QuestStore.awardBadges(context) }
        // 알림함은 운동 판정(nudge.refresh)과 배지 주기 뒤에 채운다(그 결과를 쓴다).
        // 다시 열 때도 남은 실시간 카드를 정리한다(앱 시작 때만 하면 백그라운드에서 돌아온 앱은 안 거친다).
        .onChange(of: scenePhase) { _, p in if p == .active { ScoreboardStore.shared.reconcileActivities(); RoutineActivity.shared.endOrphans(); QuestStore.awardBadges(context); Task { await TeamReminder.reschedule(context); await RecordReminderService.reschedule(context); await CareReminderService.reschedule(context); await nudge.refresh(); await InboxStore.sync(context, pending: nudge.pending) }; WidgetBridge.refresh(context) } }
        // 기록 시트를 닫으면 위젯 숫자를 바로 맞춘다. 오늘 기록을 남겼으면 오늘 밤 기록 알림도 지운다(다시 짠다).
        .onChange(of: newEntry == nil) { _, closed in if closed { WidgetBridge.refresh(context); nudge.recheck(); Task { await RecordReminderService.reschedule(context); await CareReminderService.reschedule(context) } } }
        // 기록 알림(팀 일정 끝)을 누르면 그 일정으로 채운 기록 화면을 연다.
        .onChange(of: nudge.openedEventID) { _, id in
            guard let id else { return }
            nudge.openedEventID = nil
            jumper.request = .entry(.event(id))
        }
        // 평소 타는 날 기록 알림을 누르면 그날 기록 화면을 연다.
        .onChange(of: nudge.openedUsualAt) { _, at in
            guard let at else { return }
            nudge.openedUsualAt = nil
            jumper.request = .recordFor(at)
        }
        // 기록 안 된 운동 알림을 누르면 그 운동으로 기록 화면을 연다.
        .onChange(of: nudge.opened) { _, w in
            guard let w else { return }
            nudge.opened = nil
            // 데일리 기록은 운동을 하키 기록 대신 그날 일기로 남긴다.
            guard useMode.shows(.workoutAsHockey) else { jumper.request = .entry(.journal(w.start)); return }
            // 이미 기록한 운동이면 또 만들지 않고 남긴 기록을 보여 준다.
            jumper.request = WorkoutNudgeService.isLogged(w, context: context) ? .recordDay(w.start) : .entry(.workout(w))
        }
        .task { await nudge.refresh(); await InboxStore.sync(context, pending: nudge.pending) }
        .sheet(isPresented: $showingInbox, onDismiss: {
            if let j = jumper.afterInbox { jumper.afterInbox = nil; jumper.go(j) }
        }) { NavigationStack { InboxView() }.environment(jumper) }
        // 잠금 화면·다이내믹 아일랜드의 점수판을 누르면 점수판으로 바로 연다.
        .onOpenURL { url in
            guard url.scheme == "mahada" else { return }
            if url.host == "scoreboard" { jumper.request = .entry(.scoreboard(nil)) }   // handle()이 전체 화면으로 연다
        }
        .confirmationDialog("무엇을 기록할까요?", isPresented: $showingQuickMenu, titleVisibility: .visible) {
            if useMode.shows(.hockeyEntries) {
                Button("수업 기록") { newEntry = .session(.lesson) }
                Button("자유 연습") { newEntry = .session(.freePractice) }
                Button("정규게임 리뷰") { newEntry = .session(.regularGame) }
                Button("미니게임 리뷰") { newEntry = .session(.miniGame) }
            }
            if useMode.shows(.scoreboard) {
                // 진행 중인 경기가 있으면 이어서 연다(점수는 기기에 저장돼 있다).
                Button(ScoreboardStore.shared.current == nil ? "경기 점수판" : "경기 점수판 (진행 중)") { jumper.request = .entry(.scoreboard(nil)) }
            }
            if useMode.shows(.hockeyEntries) {
                Button("드릴 시작") { newEntry = .practice }
            }
            Button("하루 일기") { newEntry = .journal(Date()) }
            if tabs.contains(.condition) {
                // 몸 상태는 컨디션 탭의 '오늘 몸 상태'에서 고른다.
                Button("오늘 몸 상태 남기기") { resets[.condition, default: 0] += 1; tab = .condition }
            }
        }
        .fullScreenCover(item: $scoreCover) { c in
            NavigationStack { ScoreboardView(eventID: c.eventID) }
                .environment(jumper)
        }
        .sheet(item: $newEntry) { entry in
            // 시트는 위에 건 .environment(jumper)를 못 받는다(시트가 그보다 바깥 수식어라서).
            // 없으면 기록 화면의 '설정 열기' 같은 바로 가기가 jumper == nil로 아무 일도 안 했다. 시트 안에도 다시 건다.
            Group {
            switch entry {
            case .session(let type, let date):
                NavigationStack { SessionEditorView(newType: type, startsAt: date ?? Date(), fromNow: date == nil) }
            case .journal(let date):
                NavigationStack { JournalEditorView(newDate: date) }
            case .workout(let w):
                if useMode.shows(.workoutAsHockey) {
                    NavigationStack { SessionEditorView(newType: lastType, startsAt: w.start, workout: w) }
                } else {
                    NavigationStack { JournalEditorView(newDate: w.start) }
                }
            case .event(let id):
                NavigationStack { SessionEditorView(newType: .regularGame, eventID: id) }
            case .scoreboard(let id):
                // 실제로는 handle()이 전체 화면으로 돌려 보낸다. 혹시 시트로 오면 같은 화면을 띄운다.
                NavigationStack { ScoreboardView(eventID: id) }
            case .scoreResult(let b):
                NavigationStack { SessionEditorView(newType: b.kind, startsAt: b.startedAt, scoreboard: b) }
            case .firstSkate:
                NavigationStack { FirstSkateEditor() }
            case .practice:
                NavigationStack {
                    PracticeView().toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { newEntry = nil } } }
                }
            }
            }
            .environment(jumper)
        }
    }

    /// 탭 하나의 화면 스택. 고르지 않은 탭은 보이지도, 눌리지도, 접근성에 잡히지도 않는다.
    private func stack<Content: View>(_ t: Tab, @ViewBuilder content: () -> Content) -> some View {
        let on = tab == t
        return NavigationStack { content().toolbar { plusButton } }
            .id(resets[t, default: 0])
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
    }

    @ToolbarContentBuilder
    private var plusButton: some ToolbarContent {
        // 알림함 종은 (+) 왼쪽, 모든 탭에 같게(탭마다 묶음 폭이 같아야 한다 — test_top_right_bar_same_size_on_every_tab).
        ToolbarItem(placement: .topBarTrailing) {
            InboxBellButton { showingInbox = true }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                showingQuickMenu = true
            } label: {
                BarIcon(name: "plus.circle.fill", size: 26, tint: Theme.neonPink)
            }
            .accessibilityLabel("새 기록")
        }
    }
}

/// 직접 그린 하단 바. 가운데 홈은 크고 솟은 원형 버튼.
struct MahadaTabBar: View {
    @Binding var selection: RootView.Tab
    /// 지금 모드의 탭(RootView.Tab.tabs(for:)). 홈은 그 안에서 솟은 가운데 칸으로 그린다.
    let tabs: [RootView.Tab]
    /// 이미 고른 탭을 다시 눌렀을 때.
    var onReselect: (RootView.Tab) -> Void = { _ in }

    private func pick(_ t: RootView.Tab) {
        if selection == t { onReselect(t) } else { selection = t }
    }

    /// 홈 원이 제자리에서 위로 올라가는 거리.
    static let raise: CGFloat = 14
    /// 바 위에 두는 투명한 띠. 솟은 원과 그 그림자가 여기 들어가므로 화면 내용이 원 뒤에 가려지지 않는다.
    /// (예전엔 raise와 같았고 홈 칸 높이도 50으로 잡아, 실제 바보다 24pt 짧은 여백이 나와 맨 아래 글이 원에 가렸다. 2026-11-20)
    static let overhang: CGFloat = raise + 8
    private static let itemHeight: CGFloat = 50
    /// 홈 칸은 원(58) + 글자라 다른 칸보다 크다. 바 높이 계산이 어긋나지 않게 고정한다.
    private static let homeHeight: CGFloat = 74
    private static let padTop: CGFloat = 6
    private static let padBottom: CGFloat = 4
    /// 기기 아래 안전영역을 뺀 바 전체 높이. 각 탭 내용은 이만큼 아래 여백을 둔다.
    static let height: CGFloat = overhang + padTop + homeHeight + padBottom

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Self.overhang)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(tabs, id: \.self) { t in
                    if t == .home { homeButton } else { item(t) }
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, Self.padTop)
            .padding(.bottom, Self.padBottom)
            .background(.bar, ignoresSafeAreaEdges: .bottom)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private func item(_ t: RootView.Tab) -> some View {
        let on = selection == t
        return Button {
            pick(t)
        } label: {
            VStack(spacing: 3) {
                AppIcon(t.symbol, size: 23)
                Text(t.title).font(.system(size: 11.5, weight: on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? Theme.accent : Theme.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: Self.itemHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tab-\(t.title)")
        .accessibilityLabel(t.title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// 가운데 홈: 위로 솟은 원. 선택되면 코발트 채움, 아니면 테두리.
    private var homeButton: some View {
        let on = selection == .home
        return Button {
            pick(.home)
        } label: {
            VStack(spacing: 2) {
                ZStack {
                    Circle().fill(on ? Theme.cobalt : Theme.card)
                        .overlay(Circle().stroke(Theme.cobalt, lineWidth: on ? 0 : 2))
                        .shadow(color: Theme.cobalt.opacity(on ? 0.35 : 0.15), radius: 10, y: 4)
                    AppIcon("house.fill", size: 28)
                        .foregroundStyle(on ? .white : Theme.accent)
                }
                .frame(width: 58, height: 58)
                .offset(y: -Self.raise)
                Text("홈").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(on ? Theme.accent : Theme.inkSecondary)
                    .offset(y: -12)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.homeHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tab-홈")
        .accessibilityLabel("홈")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
