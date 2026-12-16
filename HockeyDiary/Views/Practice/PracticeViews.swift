import SwiftUI
import SwiftData
import HockeyCore

/// 드릴만 따로 여는 화면(홈 '드릴 시작', (+) 메뉴). 훈련 탭 안에서는 DrillSection을 바로 쓴다.
struct PracticeView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScreenHeader(eyebrow: "", title: "드릴", subtitle: "루틴 하나, 드릴 하나.")
                DrillSection()
            }
            .padding(.horizontal, Theme.screenPadding).padding(.vertical, 12)
        }
        .screenBackground()
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
    }
}

/// 훈련 탭의 드릴 갈래: 오늘의 집중, 나의 루틴, 하키 아카데미, 드릴 하나, 최근 드릴.
struct DrillSection: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PracticeRoutine.createdAt) private var routines: [PracticeRoutine]
    @Query(sort: \DrillLog.at, order: .reverse) private var logs: [DrillLog]
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]

    @State private var running: RoutineRun?
    @State private var pickingDrill = false
    @State private var editingRoutine: PracticeRoutine?
    @State private var creatingRoutine = false
    @State private var pickingTemplate = false

    var body: some View {
        VStack(spacing: 12) {
            focusCard
            GoalPlanCard()
            SectionHeader(title: "내 루틴")
            Card {
                ForEach(routines) { r in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.subheadline.bold()).foregroundStyle(Theme.title)
                            Text("\(StarterRoutine.summary(r.items))\(r.lastUsedAt.map { " · 마지막 연습 \(ElapsedText.since($0))" } ?? "")")
                                .font(.caption).foregroundStyle(Theme.inkSecondary)
                        }
                        Spacer()
                        Button { editingRoutine = r } label: { AppIcon("slider.horizontal.3") }
                            .buttonStyle(.borderless).accessibilityLabel("\(r.name) 고치기")
                        Button {
                            running = RoutineRun(routine: r)
                        } label: {
                            Label("시작", icon: "play.fill").font(.footnote.bold())
                                .padding(.horizontal, 12).frame(minHeight: 36)
                                .background(Theme.neonPink, in: Capsule()).foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(r.name) 시작")
                        .disabled(r.items.isEmpty)
                    }
                    .frame(minHeight: Theme.touch)
                }
                Button { creatingRoutine = true } label: { Label("새 루틴 만들기", icon: "plus") }
                Button { pickingTemplate = true } label: { Label("템플릿에서 가져오기", icon: "square.on.square") }
            }
            SectionHeader(title: "하키 아카데미")
            AcademyGrid { pickingDrill = true }
            Card(tint: Theme.cobaltSoft) {
                CardHeader(title: "드릴 하나만", systemImage: "figure.hockey", iconColor: Theme.accent)
                Text("루틴 없이 지금 하고 싶은 드릴만 골라서 해요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
                Button { pickingDrill = true } label: {
                    Label("드릴 고르기", icon: "magnifyingglass").frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
                // 연한 테두리 버튼은 눌리지 않는 것처럼 보였다(처음 시작한 사람 따라가기).
                .buttonStyle(CobaltButtonStyle())
            }
            ShotPracticeCard()
            recentCard
        }
        .onAppear { PracticeStore.seedRoutinesIfNeeded(context) }
        .fullScreenCover(item: $running) { run in
            NavigationStack { RoutineRunView(run: run) }
        }
        .sheet(isPresented: $pickingDrill) {
            NavigationStack {
                DrillPickerView(title: "드릴 고르기") { drill in
                    pickingDrill = false
                    running = RoutineRun(single: drill)
                }
            }
        }
        .sheet(item: $editingRoutine) { r in NavigationStack { RoutineEditorView(routine: r) } }
        .sheet(isPresented: $creatingRoutine) { NavigationStack { RoutineEditorView(routine: nil) } }
        .sheet(isPresented: $pickingTemplate) { NavigationStack { RoutineTemplatePicker(mine: Set(routines.map(\.name))) } }
    }

    /// 오늘의 집중: 마지막 기록의 '다음 목표'를 오늘 연습으로 잇는다. 목표가 없으면 첫 루틴을 권한다.
    @ViewBuilder
    private var focusCard: some View {
        let goal = sessions.first { !$0.nextGoal.isEmpty }?.nextGoal
        let first = routines.first { !$0.items.isEmpty }
        HeroCard(gradient: Theme.drillGradient) {
            Text("오늘 할 것").font(.system(size: 12, weight: .semibold)).tracking(0.6).foregroundStyle(.white.opacity(0.75))
            Text(goal ?? "오늘은 뭘 다듬을까요?").font(.title3.bold()).foregroundStyle(.white)
            Text(goal == nil ? "수업 기록에 '다음 목표'를 적어 두면 다음 연습 때 그 목표가 먼저 보여요." : "지난 수업에서 정한 목표, 오늘 드릴로 이어 가요.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.85))
            if let first {
                Button { running = RoutineRun(routine: first) } label: {
                    Text("오늘 훈련 시작").font(.headline).foregroundStyle(Theme.drillInk)
                        .frame(maxWidth: .infinity, minHeight: Theme.touch)
                        .background(.white, in: RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var recentCard: some View {
        let recent = Array(logs.prefix(8))
        Card {
            CardHeader(title: "최근 드릴", systemImage: "clock.arrow.circlepath",
                       trailing: logs.isEmpty ? nil : "드릴한 날 \(DrillStats.practiceDays(logs.compactMap(\.entry)))일")
            if recent.isEmpty {
                EmptyHint(text: "아직 드릴 기록이 없어요. 위에서 루틴을 시작해 보세요.")
            }
            ForEach(recent) { log in
                HStack {
                    AppIcon(DrillCatalog.drill(log.drillKey)?.outdoor == true ? "figure.run" : (log.offIce ? "house.fill" : "snowflake")).foregroundStyle(Theme.accent).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(log.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                        Text("\(log.at.dayTitle) \(log.at.timeTitle)\(log.skillName.isEmpty ? "" : " · \(log.skillName)")")
                            .font(.caption).foregroundStyle(Theme.inkSecondary)
                    }
                    Spacer()
                    Text(log.amountText).font(.subheadline.bold())
                }
                .frame(minHeight: 36)
            }
        }
    }
}

/// 한 번의 연습 진행 상태(루틴 전체 또는 드릴 하나).
final class RoutineRun: Identifiable, ObservableObject {
    let id = UUID()
    let routine: PracticeRoutine?
    let items: [RoutineItem]
    @Published var index = 0

    init(routine: PracticeRoutine) {
        self.routine = routine
        self.items = routine.items
    }

    init(single drill: Drill) {
        self.routine = nil
        self.items = [RoutineItem(drillKey: drill.key, target: drill.defaultTarget)]
    }

    var current: (Drill, RoutineItem)? {
        guard items.indices.contains(index), let d = DrillCatalog.drill(items[index].drillKey) else { return nil }
        return (d, items[index])
    }
}

/// 드릴 진행 화면: 큰 타이머(분) 또는 큰 횟수 버튼. 끝나면 기록으로 남긴다.
struct RoutineRunView: View {
    @Environment(AppJumper.self) private var jumper: AppJumper?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var run: RoutineRun

    @State private var count = 0
    @State private var secondsLeft = 0
    @State private var timerOn = false
    /// 끝나는 시각으로 세는 타이머. secondsLeft·timerOn은 화면에 보여 주는 값이다.
    @State private var countdown = Countdown(seconds: 0)
    @State private var done: [String] = []
    @State private var finishedTick = 0
    @State private var repTick = 0
    /// 소리로 세기. 기본 켬, 한 번 끄면 기억한다.
    @AppStorage("practiceVoice") private var voiceOn = true

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if let (drill, item) = run.current {
                drillScreen(drill, item)
            } else {
                summaryScreen
            }
        }
        .screenBackground()
        .navigationTitle(run.routine?.name ?? "드릴")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("그만하기") { stop() } }
        }
        .onReceive(timer) { _ in
            guard timerOn, secondsLeft > 0 else { return }
            // 틱을 세지 않고 끝나는 시각에서 다시 계산한다(잠금·백그라운드에서 틱이 빠져도 맞게).
            let now = Date(), before = secondsLeft
            secondsLeft = countdown.secondsLeft(at: now)
            switch Countdown.cue(from: before, to: secondsLeft) {
            case .minuteLeft: if voiceOn { Speaker.shared.say("1분 남았어요") }
            case .tenSeconds: if voiceOn { Speaker.shared.say("10초") }
            case .finished:
                countdown.pause(at: now); timerOn = false; finishedTick += 1
                if voiceOn { Speaker.shared.say("끝. 잘했어요") }
            case nil: break
            }
        }
        .sensoryFeedback(.success, trigger: finishedTick)
        .sensoryFeedback(.selection, trigger: repTick)
        // 다음 드릴로 넘어갈 땐 +1과 다른 묵직한 진동.
        .sensoryFeedback(.impact(weight: .heavy), trigger: run.index)
        .onAppear {
            // 화면이 잠기면 앱이 멈춰 음성 안내(1분 남았어요·끝)가 안 나온다. 연습 중엔 자동 잠금을 끈다.
            UIApplication.shared.isIdleTimerDisabled = true
            resetForCurrent()
            if let state = activityState { RoutineActivity.shared.start(routineName: run.routine?.name ?? "드릴", state: state) }
        }
        .onChange(of: run.index) { _, _ in pushActivity() }
        .onChange(of: timerOn) { _, _ in pushActivity() }
        .onChange(of: count) { _, _ in pushActivity() }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            RoutineActivity.shared.end()
        }
    }

    /// 잠금 화면·다이내믹 아일랜드에 보여 줄 지금 상태. 드릴이 끝났으면 nil.
    private var activityState: RoutineActivityAttributes.ContentState? {
        guard let (drill, item) = run.current else { return nil }
        return .init(drillTitle: drill.title, skillName: drill.skillName, index: run.index + 1, total: run.items.count,
                     endDate: timerOn && secondsLeft > 0 ? countdown.endsAt : nil,
                     secondsLeft: secondsLeft, count: count, target: item.target, isMinutes: drill.unit == .minutes)
    }

    private func pushActivity() {
        if let state = activityState { RoutineActivity.shared.update(state) } else { RoutineActivity.shared.end() }
    }

    private func drillScreen(_ drill: Drill, _ item: RoutineItem) -> some View {
        VStack(spacing: 16) {
            HStack {
                if run.items.count > 1 {
                    Text("\(run.index + 1) / \(run.items.count)").font(.caption.bold()).foregroundStyle(Theme.inkSecondary)
                }
                Spacer()
                Toggle(isOn: $voiceOn) { Label("소리로 세기", icon: voiceOn ? "speaker.wave.2.fill" : "speaker.slash") }
                    .toggleStyle(.button).font(.caption.bold()).tint(Theme.accent)
            }
            Card(tint: drill.recorded ? Theme.cobalt : Theme.mint) {
                Text(drill.recorded ? drill.skillName : "잠깐 쉬어요").font(.caption.bold()).foregroundStyle(.white.opacity(0.85))
                Text(drill.title).font(.title2.bold()).foregroundStyle(.white)
                Text(drill.howTo).font(.subheadline).foregroundStyle(.white)
            }
            if drill.unit == .minutes {
                timerBlock(item)
            } else {
                counterBlock(item)
            }
            Spacer()
            HStack(spacing: 10) {
                Button {
                    saveAndNext(drill, amount: drill.unit == .minutes ? max(0, item.target - secondsLeft / 60 - (secondsLeft % 60 > 0 ? 1 : 0)) : count, skipped: true)
                } label: {
                    Text("건너뛰기").font(.headline).foregroundStyle(Theme.accentText)
                        .frame(maxWidth: .infinity, minHeight: Theme.touch)
                        .background(Theme.cobaltSoft, in: RoundedRectangle(cornerRadius: Theme.buttonCorner, style: .continuous))
                }
                    .buttonStyle(.plain)
                Button {
                    saveAndNext(drill, amount: drill.unit == .minutes ? doneMinutes(item) : count, skipped: false)
                } label: { Text(run.index + 1 < run.items.count ? "다음 드릴" : "끝내고 저장").frame(maxWidth: .infinity, minHeight: Theme.touch) }
                    .buttonStyle(PinkButtonStyle())
            }
        }
        .padding(16)
    }

    private func timerBlock(_ item: RoutineItem) -> some View {
        VStack(spacing: 12) {
            Text(String(format: "%d:%02d", secondsLeft / 60, secondsLeft % 60))
                .font(.system(size: 72, weight: .black, design: .rounded)).monospacedDigit()
                .foregroundStyle(secondsLeft == 0 ? Theme.success : Theme.title)
            Text(secondsLeft == 0 ? "다 했어요! 다음으로 넘어가요." : "목표 \(item.target)분").font(.subheadline).foregroundStyle(Theme.inkSecondary)
            HStack(spacing: 10) {
                Button { toggleTimer() } label: {
                    Label(timerOn ? "일시정지" : (secondsLeft == item.target * 60 ? "시작" : "계속"), icon: timerOn ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(.borderedProminent).tint(Theme.cobalt).disabled(secondsLeft == 0)
                Button { setTimer(seconds: item.target * 60) } label: {
                    AppIcon("arrow.counterclockwise").frame(width: 56, height: 56)
                }
                .buttonStyle(.bordered).accessibilityLabel("타이머 처음부터")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    private func counterBlock(_ item: RoutineItem) -> some View {
        VStack(spacing: 12) {
            // 큰 숫자는 하나만: 목표 전엔 남은 횟수, 다 하면 한 횟수.
            let left = max(item.target - count, 0)
            Text("\(count >= item.target ? count : left)")
                .font(.system(size: 96, weight: .black, design: .rounded)).monospacedDigit()
                .foregroundStyle(count >= item.target ? Theme.success : Theme.title)
                .contentTransition(.numericText())
                .accessibilityLabel(count >= item.target ? "\(count)번 했어요" : "\(left)번 남았어요")
            // 큰 숫자 아래 줄이라 '번 남았어요'로 이어 붙이면 '10 / 번 남았어요'로 끊겨 읽혔다. 줄 혼자서도 읽히게 쓴다.
            Text(count >= item.target ? "목표 \(item.target)번 다 했어요!" : "남은 횟수예요 · 지금까지 \(count)번").font(.subheadline).foregroundStyle(Theme.inkSecondary)
            HStack(spacing: 10) {
                Button { if count > 0 { count -= 1 } } label: { AppIcon("minus").frame(width: 64, height: 64) }
                    .buttonStyle(.bordered).accessibilityLabel("횟수 하나 빼기")
                Button {
                    withAnimation(.snappy) { count += 1 }
                    repTick += 1
                    if count == item.target { finishedTick += 1 }
                    if voiceOn, let line = Speaker.repLine(count: count, target: item.target) { Speaker.shared.say(line) }
                } label: {
                    Text("+1").font(.title.bold()).frame(maxWidth: .infinity, minHeight: 64)
                }
                .accessibilityLabel("횟수 하나 더하기")
                .buttonStyle(.borderedProminent).tint(Theme.cobalt)
                Button {
                    let before = count
                    withAnimation(.snappy) { count += 5 }
                    repTick += 1
                    if before < item.target && count >= item.target { finishedTick += 1 }
                    if voiceOn { Speaker.shared.say(count >= item.target && before < item.target ? "\(count)번. 목표 다 했어요" : "\(count)번") }
                } label: { Text("+5").font(.headline).frame(width: 64, height: 64) }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("횟수 다섯 더하기")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    private var summaryScreen: some View {
        VStack(spacing: 16) {
            AppIcon("checkmark.seal.fill", size: 64.4).foregroundStyle(Theme.neonPink)
            Text("오늘 훈련 끝!").font(.title.bold()).foregroundStyle(Theme.title)
            if done.isEmpty {
                Text("저장한 드릴이 없어요.").foregroundStyle(Theme.inkSecondary)
            } else {
                Card {
                    ForEach(done, id: \.self) { Text("· \($0)").font(.subheadline) }
                }
            }
            HStack(spacing: 8) {
                Text("오늘 한 드릴은 성장 탭의 기술 성장에서 볼 수 있어요.").font(.caption).foregroundStyle(Theme.inkSecondary)
                Button("성장 보기") { dismiss(); jumper?.go(.tab(.growth)) }.font(.caption.bold()).tint(Theme.accentText)
            }
            Spacer()
            Button { dismiss() } label: { Text("닫기").frame(maxWidth: .infinity, minHeight: Theme.touch) }
                .buttonStyle(PinkButtonStyle())
        }
        .padding(16)
    }

    private func doneMinutes(_ item: RoutineItem) -> Int {
        let used = item.target * 60 - secondsLeft
        guard used >= 15 else { return 0 }
        return max(1, Int((Double(used) / 60).rounded()))
    }

    private func resetForCurrent() {
        count = 0
        setTimer(seconds: (run.current?.1.target ?? 1) * 60)
    }

    /// 타이머를 멈춘 채 주어진 길이로 맞춘다.
    private func setTimer(seconds: Int) {
        countdown = Countdown(seconds: seconds)
        timerOn = false
        secondsLeft = seconds
    }

    /// 시작·계속 ↔ 잠깐.
    private func toggleTimer() {
        let now = Date()
        if timerOn { countdown.pause(at: now) } else { countdown.start(at: now) }
        secondsLeft = countdown.secondsLeft(at: now)
        timerOn = countdown.isRunning
    }

    /// 그만하기: 지금 드릴에서 한 만큼(0보다 크면) 남기고, 앞서 끝낸 드릴까지 저장한 뒤 닫는다.
    /// 예전엔 그냥 닫혀 지금 드릴의 횟수가 사라지고, 앞 드릴은 자동 저장에만 기대고 있었다.
    private func stop() {
        var recorded = !done.isEmpty
        if let (drill, item) = run.current {
            let amount = drill.unit == .minutes ? doneMinutes(item) : count
            if amount > 0, drill.recorded { context.insert(DrillLog(drill: drill, amount: amount)); recorded = true }
        }
        if recorded { run.routine?.lastUsedAt = Date() }
        context.saveOrReport()
        dismiss()
    }

    private func saveAndNext(_ drill: Drill, amount: Int, skipped: Bool) {
        // 쉬는 시간은 타이머만 쓰고 연습 기록에는 남기지 않는다.
        if amount > 0, drill.recorded {
            context.insert(DrillLog(drill: drill, amount: amount))
            done.append("\(drill.title) \(amount)\(drill.unit.title)")
            // 드릴마다 바로 저장한다. 루틴 중간에 앱이 꺼지면 앞서 끝낸 드릴이 자동 저장에만 기대고 있었다.
            context.saveOrReport()
        }
        if run.index + 1 >= run.items.count {
            run.routine?.lastUsedAt = Date()
            context.saveOrReport()
            run.index += 1
        } else {
            run.index += 1
            resetForCurrent()
        }
    }
}

/// 드릴 고르기(기술별로 묶음, 집에서 하는 것 따로).
struct DrillPickerView: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var onPick: (Drill) -> Void
    @State private var search = ""

    /// 드릴 이름·기술 이름(초성 가능)·하는 법에서 찾는다. 띄어쓰기는 무시.
    private func matches(_ d: Drill) -> Bool {
        SkillSearch.matches(search, names: [d.title, d.skillName], texts: [d.howTo])
    }

    private var groups: [(String, [Drill])] {
        let on = Dictionary(grouping: DrillCatalog.onIce.filter(matches)) { d in SkillGuide.entries.first { $0.name == d.skillName }?.category ?? "기타" }
        let order = ["스케이팅", "퍽 컨트롤", "슈팅", "게임 운영", "기타"]
        var out = order.compactMap { k in on[k].map { (k, $0) } }
        let off = DrillCatalog.offIce.filter(matches)
        if !off.isEmpty { out.append(("집에서 (오프아이스)", off)) }
        let ground = DrillCatalog.ground.filter(matches)
        if !ground.isEmpty { out.append(("지상 운동", ground)) }
        let blocks = DrillCatalog.classBlocks.filter(matches)
        if !blocks.isEmpty { out.append(("수업·쉬는 시간", blocks)) }
        // 초급이면 쉬운 것부터: 목록 맨 위가 크로스오버·엣지 슬라럼이라 막 시작한 사람에겐 어려웠다.
        if search.isEmpty, RecordPrefs.level() == .starter {
            out.insert(("입문 추천", DrillCatalog.starters), at: 0)
        }
        return out
    }

    var body: some View {
        List {
            if groups.isEmpty {
                Text("'\(search)'에 맞는 드릴이 없어요. 기술 이름(예: 스톱, 크로스오버)으로 찾아보세요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
            ForEach(groups, id: \.0) { name, drills in
                Section(name) {
                    ForEach(drills) { d in
                        Button { onPick(d) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(d.title).font(.subheadline.bold()).foregroundStyle(.primary)
                                    Spacer()
                                    Text(d.targetText()).font(.caption.bold()).foregroundStyle(Theme.accent)
                                }
                                Text(d.skillName == d.title ? d.howTo : "\(d.skillName) · \(d.howTo)").font(.caption).foregroundStyle(Theme.inkSecondary).lineLimit(2)
                            }
                            .frame(minHeight: Theme.touch)
                        }
                    }
                }
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "드릴·기술 이름으로 찾기")
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
    }
}

/// 루틴 템플릿 고르기. 훈련 탭의 '내 루틴'과 같은 모양(카드 안 한 줄 + 핑크 캡슐 버튼)으로 보여 준다.
/// 줄을 누르면 드릴 목록을 펼친다. 가져오면 내 루틴으로 복사되고, 그 뒤로는 마음대로 고칠 수 있다.
struct RoutineTemplatePicker: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    /// 내 루틴 이름들(이미 가져온 템플릿 표시용).
    let mine: Set<String>
    @State private var open: Set<String> = []

    private var fresh: [StarterRoutine] { StarterRoutine.templates.filter { !mine.contains($0.name) } }
    private var have: [StarterRoutine] { StarterRoutine.templates.filter { mine.contains($0.name) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !fresh.isEmpty {
                    SectionHeader(title: "가져올 수 있는 루틴")
                    Card { rows(fresh, have: false) }
                }
                if !have.isEmpty {
                    SectionHeader(title: "이미 내 루틴에 있어요")
                    Card { rows(have, have: true) }
                }
                Text("가져온 다음에 드릴을 빼거나 더하고, 순서도 바꿀 수 있어요.")
                    .font(.footnote).foregroundStyle(Theme.inkSecondary)
            }
            .padding(.horizontal, Theme.screenPadding).padding(.vertical, 12)
        }
        .background(Theme.background)
        .navigationTitle("루틴 템플릿")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
    }

    @ViewBuilder private func rows(_ list: [StarterRoutine], have: Bool) -> some View {
        ForEach(Array(list.enumerated()), id: \.element.name) { i, t in
            if i > 0 { Divider() }
            TemplateRow(template: t, have: have, open: open.contains(t.name),
                        toggle: { withAnimation(.easeInOut(duration: 0.2)) { if open.contains(t.name) { open.remove(t.name) } else { open.insert(t.name) } } },
                        onImport: { PracticeStore.importTemplate(t, context: context); dismiss() })
        }
    }
}

/// 드릴 갈래(스케이팅·퍽 컨트롤·슈팅·게임 운영)의 표시 색. 펼친 목록의 작은 점에만 쓴다(버튼 색과 겹치지 않게 면을 칠하지 않는다).
enum DrillBlockColor {
    static func of(_ d: Drill) -> Color { of(category: d.category ?? SkillGuide.entries.first { $0.name == d.skillName }?.category) }
    static func of(category: String?) -> Color {
        switch category {
        case "스케이팅": return Color(hex: 0x2F6FD6)
        case "퍽 컨트롤": return Color(hex: 0x12A58A)
        case "슈팅": return Color(hex: 0xFF2D8C)
        case "게임 운영": return Color(hex: 0xF5A623)
        case "몸풀기": return Theme.mint
        default: return Color(hex: 0x7A869A)
        }
    }
}

/// 템플릿 한 줄: 이름·드릴 수·시간, 오른쪽에 가져오기. 누르면 아래로 드릴 목록.
private struct TemplateRow: View {
    let template: StarterRoutine
    let have: Bool
    let open: Bool
    let toggle: () -> Void
    let onImport: () -> Void

    private var drills: [(Drill, Int)] { template.items.compactMap { it in DrillCatalog.drill(it.drillKey).map { ($0, it.target) } } }
    private var summary: String { StarterRoutine.summary(template.items) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(action: toggle) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name).font(.subheadline.bold()).foregroundStyle(Theme.title)
                            Text(summary)
                                .font(.caption).foregroundStyle(Theme.inkSecondary)
                        }
                        Spacer(minLength: 4)
                        AppIcon(open ? "chevron.up" : "chevron.down").font(.caption.bold()).foregroundStyle(Theme.inkTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(template.name), \(summary)")
                .accessibilityHint(open ? "드릴 목록 접기" : "드릴 목록 펼치기")
                if have {
                    AppIcon("checkmark.circle.fill").foregroundStyle(Theme.inkTertiary)
                        .accessibilityLabel("내 루틴에 있어요")
                } else {
                    Button(action: onImport) {
                        Label("가져오기", icon: "square.and.arrow.down").font(.footnote.bold())
                            .padding(.horizontal, 12).frame(minHeight: 36)
                            .background(Theme.neonPink, in: Capsule()).foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(template.name) 가져오기")
                }
            }
            .frame(minHeight: Theme.touch)
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(drills.enumerated()), id: \.offset) { i, p in
                        HStack(spacing: 8) {
                            Circle().fill(DrillBlockColor.of(p.0)).frame(width: 8, height: 8)
                            Text("\(i + 1). \(p.0.title)").font(.subheadline).foregroundStyle(Theme.title)
                            // 수업·쉬는 시간은 기술 이름이 제목과 같아 두 번 보이지 않게 뺀다.
                            if p.0.skillName != p.0.title {
                                Text(p.0.skillName + (p.0.offIce ? " · 오프아이스" : "")).font(.caption).foregroundStyle(Theme.inkSecondary)
                            }
                            Spacer(minLength: 4)
                            Text(p.0.targetText(p.1)).font(.caption.bold()).foregroundStyle(Theme.inkSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.leading, 2).padding(.bottom, 4)
            }
        }
    }
}

/// 루틴 만들기·고치기: 드릴 순서와 목표량.
struct RoutineEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let routine: PracticeRoutine?

    @State private var name = ""
    @State private var items: [RoutineItem] = []
    @State private var adding = false
    @State private var loaded = false
    @State private var confirmingDelete = false

    var body: some View {
        Form {
            Section { TextField("루틴 이름 (예: 수업 전 몸풀기)", text: $name) }
            Section {
                ForEach(Array(items.enumerated()), id: \.offset) { i, it in
                    if let d = DrillCatalog.drill(it.drillKey) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.title).font(.subheadline.bold())
                                Text(d.skillName).font(.caption).foregroundStyle(Theme.inkSecondary)
                            }
                            Spacer()
                            Stepper(d.targetText(it.target), value: Binding(
                                get: { items[i].target }, set: { items[i].target = max(1, $0) }
                            ), in: 1...200, step: d.unit == .minutes ? 1 : 5)
                            .labelsHidden()
                            Text(d.targetText(it.target)).font(.caption.bold()).frame(width: 44)
                        }
                    }
                }
                .onMove { items.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { items.remove(atOffsets: $0) }
                Button { adding = true } label: { Label("드릴 추가", icon: "plus") }
            } header: {
                Text("드릴 순서 · 약 \(StarterRoutine.estimatedMinutes(items))분")
            } footer: {
                // 저장은 이름과 드릴 하나가 있어야 된다. 회색 저장 버튼만 보면 이유를 모른다.
                Text(items.isEmpty ? "드릴을 하나 이상 넣어야 저장돼요." : "길게 눌러 순서를 바꾸고, 왼쪽으로 밀어 빼요.")
            }
            if routine != nil {
                Section { Button("이 루틴 지우기", role: .destructive) { confirmingDelete = true } }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle(routine == nil ? "새 루틴" : "루틴 고치기")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("저장", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || items.isEmpty)
            }
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                DrillPickerView(title: "드릴 추가") { d in
                    items.append(RoutineItem(drillKey: d.key, target: d.defaultTarget))
                    adding = false
                }
            }
        }
        .confirmationDialog("이 루틴을 지울까요?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("지우기", role: .destructive) {
                if let routine { context.delete(routine); context.saveOrReport() }
                dismiss()
            }
        } message: { Text("연습 기록은 그대로 남아요.") }
        .onAppear {
            guard !loaded, let routine else { return }
            loaded = true
            name = routine.name
            items = routine.items
        }
    }

    private func save() {
        if let routine {
            routine.name = name.trimmingCharacters(in: .whitespaces)
            routine.items = items
        } else {
            context.insert(PracticeRoutine(name: name.trimmingCharacters(in: .whitespaces), items: items))
        }
        context.saveOrReport()
        dismiss()
    }
}
