import SwiftUI
import HockeyCore

/// 건강 앱에서 무엇을 왜 읽는지. 첫 화면 안내와 연결 화면이 같은 글을 쓴다.
struct HealthReadItems: View {
    private let items: [(String, String, String)] = [
        ("bed.double.fill", "수면", "하키 전날 밤 수면 시간이 그날 기록 옆에 같이 나와요."),
        ("heart.fill", "심박수", "수업이나 경기 중 평균·최고 심박이 보여요."),
        ("figure.hockey", "운동", "워치나 가민이 잰 운동 시간을 기록에 가져와요."),
    ]

    var body: some View {
        ForEach(items, id: \.1) { icon, title, why in
            HStack(alignment: .top, spacing: 12) {
                AppIcon(icon).foregroundStyle(Theme.mintText).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(why).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// 기기 연동 (S07). 데이터마다 왜 읽는지 먼저 설명하고, 사용자가 누를 때만 iOS 권한 화면을 띄운다.
struct HealthConnectView: View {
    @AppStorage(HealthPrefs.enabledKey) private var enabled = false
    @AppStorage(HealthPrefs.maxHRKey) private var maxHRForSettings = HealthPrefs.defaultMaxHR
    @AppStorage(WorkoutNudgeService.notifyKey) private var nudgeNotify = false
    @State private var notifyDenied = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var requesting = false
    @State private var errorText: String?

    var body: some View {
        List {
            Section {
                HealthReadItems()
            } header: {
                // 영어 이름을 같이 적는다(심사 2.5.1). 'HealthKit'은 개발자용 말이라 화면에 쓰지 않는다(애플 디자인 지침).
                Text("Apple 건강 앱(Apple Health)에서 읽는 데이터").textCase(nil)
            } footer: {
                Text("읽기만 하고, 저장하거나 보내지 않아요. 워치로 잰 하키 운동만 건강 앱에 저장돼요.")
            }

            Section {
                if !HealthService.shared.isAvailable {
                    Text("이 기기에서는 Apple 건강을 쓸 수 없어요.").foregroundStyle(Theme.inkSecondary)
                } else if enabled {
                    Label("연결됨", icon: "checkmark.circle.fill").foregroundStyle(Theme.mintText)
                    Button("건강 데이터 그만 보기", role: .destructive) { enabled = false }
                } else {
                    Button {
                        connect()
                    } label: {
                        Label(requesting ? "여는 중…" : "Apple 건강 연결하기", icon: "heart.text.square.fill")
                            .frame(maxWidth: .infinity, minHeight: Theme.touch)
                    }
                    .buttonStyle(PinkButtonStyle())
                    .disabled(requesting)
                    .listRowBackground(Color.clear)
                }
                if let errorText { Text(errorText).font(.footnote).foregroundStyle(Theme.danger) }
            } footer: {
                Text("연결 안 해도 기록은 다 쓸 수 있어요. 허용 항목은 아이폰 설정 > 건강에서 바꿔요.")
            }

            if enabled { ReadWorkoutsSection() }

            if enabled {
                Section {
                    Toggle("하키 운동이 들어오면 알려 주기", isOn: Binding(get: { nudgeNotify }, set: { on in
                        if on { Task { nudgeNotify = await WorkoutNudgeService.requestPermission(); notifyDenied = !nudgeNotify } } else { nudgeNotify = false }
                    }))
                    if notifyDenied { NotificationDeniedNote() }
                } footer: {
                    Text("워치나 가민이 잰 하키·스케이팅이 건강 앱에 들어왔는데 기록이 없으면 알림을 보내요. 꺼도 홈에는 보여요.")
                }
                CycleConsentSection()
            }

            if enabled {
                Section {
                    Stepper("최고 심박 \(maxHRForSettings)", value: $maxHRForSettings, in: 120...220, step: 5)
                } header: {
                    Text("심박 구간 기준")
                } footer: {
                    Text("보통 220에서 나이를 뺀 값이에요. 운동 중 더 높게 나온 적이 있으면 그 값으로 올려 주세요.")
                }
            }

            Section {
                ForEach(Array(["Garmin Connect 앱 열기", "설정 > 연결된 앱", "Apple 건강 켜기"].enumerated()), id: \.offset) { i, step in
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(.caption.bold()).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(Theme.mint, in: Circle())
                        Text(step).font(.subheadline)
                    }
                }
            } header: {
                Text("가민을 쓴다면")
            } footer: {
                Text("운동이 끝나면 Garmin Connect를 한 번 열어 주세요. 가민이 동기화한 뒤에 마하다에 보여요.")
            }
        }
        .navigationTitle("Apple 건강")
        .navigationBarTitleDisplayMode(.inline)
        // 아이폰 설정에서 알림을 끄면 스위치는 켜진 채 알림만 안 왔다. 화면이 보일 때·앞으로 올 때 다시 본다.
        .task(id: scenePhase) {
            if scenePhase == .active { notifyDenied = await NotificationAuth.deniedNote(current: notifyDenied, toggleOn: nudgeNotify) }
        }
    }

    private func connect() {
        requesting = true
        errorText = nil
        Task {
            do {
                try await HealthService.shared.requestAccess()
                enabled = true
                // 연결하면 '기록할까요?' 알림도 같이 켠다(이 앱이 가장 많이 도와줄 수 있는 순간이라).
                nudgeNotify = await WorkoutNudgeService.requestPermission()
                WorkoutNudgeService.shared.observe()
                await WorkoutNudgeService.shared.refresh()
            } catch {
                errorText = "권한 화면을 열지 못했어요. 잠시 뒤 다시 해 주세요."
            }
            requesting = false
        }
    }
}

/// 건강 앱에서 실제로 읽힌 운동(최근 30일). 가민과 Apple 건강을 연동했는데도 마하다에 안 들어올 때,
/// 고친 뒤 바로 들어오는지 앱 안에서 확인하게 한다(빌드 134 '안 보여요' 알림 뒤 요청).
/// iOS는 읽기 권한이 없으면 빈 결과만 준다 — 그래서 0개면 단정하지 않고 확인 순서를 보여 준다.
struct ReadWorkoutsSection: View {
    @State private var workouts: [HealthWorkout]?
    @State private var failed = false

    var body: some View {
        Section {
            if let workouts {
                if workouts.isEmpty {
                    Text("최근 30일에 읽힌 운동이 없어요.").font(.subheadline.bold())
                    ForEach(Array(Self.checks.enumerated()), id: \.offset) { i, c in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(i + 1)").font(.caption.bold()).foregroundStyle(.white)
                                .frame(width: 22, height: 22).background(Theme.mint, in: Circle())
                            Text(c).font(.subheadline)
                        }
                    }
                } else {
                    ForEach(workouts.prefix(10), id: \.id) { w in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(w.start.formatted(.dateTime.month().day().weekday(.abbreviated))) · \(w.activityName)")
                                    .font(.subheadline.bold())
                                Text("\(minutesText(max(1, Int((w.end.timeIntervalSince(w.start) / 60).rounded())))) · \(w.source)")
                                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                            }
                            Spacer()
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if workouts.count > 10 { Text("외 \(workouts.count - 10)개").font(.caption).foregroundStyle(Theme.inkSecondary) }
                }
            } else if failed {
                Text("건강 앱을 읽지 못했어요. 아이폰 잠금을 풀고 다시 눌러 주세요.").font(.subheadline).foregroundStyle(Theme.danger)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Button { Task { await load() } } label: { Label("건강 앱에서 운동 다시 읽기", icon: "arrow.clockwise") }
        } header: {
            Text(workouts.map { "건강 앱에서 읽힌 운동 (최근 30일 · \($0.count)개)" } ?? "건강 앱에서 읽힌 운동 (최근 30일)")
        } footer: {
            Text("가민·워치 운동이 여기 보이면 마하다가 읽을 수 있는 거예요. 안 보이면 위 순서대로 확인한 뒤 다시 읽어 보세요.")
        }
        .task { await load() }
    }

    static let checks = [
        "아이폰 설정 › 건강 › 데이터 접근 및 기기 › 마하다에서 '운동' 읽기 켜기",
        "Garmin Connect › 설정 › 연결된 앱 › Apple 건강에서 '운동(활동)' 켜기",
        "운동 뒤 Garmin Connect를 한 번 열기(가민은 연동한 뒤에 잰 운동만 넘겨요)",
    ]

    private func load() async {
        failed = false
        let now = Date()
        do {
            workouts = try await HealthService.shared.workouts(from: now.addingTimeInterval(-30 * 24 * 3600), to: now)
                .sorted { $0.start > $1.start }
        } catch {
            failed = true
        }
    }
}

/// 활동 상세의 건강 카드.
struct SessionHealthCard: View {
    let start: Date
    let end: Date
    @AppStorage(HealthPrefs.enabledKey) private var enabled = false
    @AppStorage(HealthPrefs.maxHRKey) private var maxHR = HealthPrefs.defaultMaxHR
    @State private var health: SessionHealth?
    @State private var loading = false

    var body: some View {
        if enabled {
            Card {
                CardHeader(title: "Apple 건강", systemImage: "heart.text.square", trailing: "Apple 건강에서")
                if loading && health == nil {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let h = health, !h.isEmpty {
                    if let n = h.night {
                        row("bed.double.fill", "전날 밤 수면", minutesText(n.asleepMinutes),
                            "\(n.start.timeTitle) ~ \(n.end.timeTitle)")
                    }
                    if let avg = h.averageHeartRate, let mx = h.maxHeartRate {
                        row("heart.fill", "심박", "평균 \(Int(avg.rounded())) · 최고 \(Int(mx.rounded()))", "bpm")
                    }
                    ForEach(h.workouts) { w in
                        row("applewatch", "\(w.source) · \(w.activityName)", minutesText(w.minutes),
                            w.kilocalories.map { "\(Int($0)) kcal" })
                    }
                    if h.workouts.count > 1 {
                        Text("기기 \(h.workouts.count)대가 같은 활동을 쟀어요. 겹치는 시간은 한 번만 쳐서 \(minutesText(h.mergedWorkoutMinutes))이에요.")
                            .font(.caption).foregroundStyle(Theme.inkSecondary)
                    }
                    if h.samples.count >= 6 {
                        HeartZoneBar(seconds: HeartZones.seconds(h.samples, maxHR: Double(maxHR)), maxHR: maxHR)
                        let spans = ShiftDetector.estimate(h.samples)
                        if !spans.isEmpty {
                            row("arrow.left.arrow.right", "심박으로 짐작한 시프트 (실험)",
                                "\(spans.count)번", "뛴 시간 약 \(minutesText(ShiftDetector.onIceSeconds(spans) / 60))")
                            Text("심박이 계속 높았던 구간을 뛴 시간으로 친 거예요. 워치에서 직접 누른 시프트가 더 정확해요.")
                                .font(.caption).foregroundStyle(Theme.inkSecondary)
                        }
                    }
                } else {
                    EmptyHint(text: "이 시간에 건강 앱 기록이 없어요. 권한이 꺼져 있거나 아직 동기화 전일 수 있어요.",
                              systemImage: "heart.slash")
                }
            }
            .task(id: start) { await load() }
        } else if HealthService.shared.isAvailable {
            // 연결 전에도 여기에 무엇이 나올지 보여 준다(비워 두면 건강 앱을 쓰는 줄 알 수 없다, 심사 2.5.1).
            Card {
                CardHeader(title: "Apple 건강", systemImage: "heart.text.square")
                Text("Apple 건강 앱(Apple Health)을 연결하면 전날 밤 수면과 운동 중 심박을 여기서 같이 볼 수 있어요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                NavigationLink { HealthConnectView() } label: {
                    Label("Apple 건강 연결하기", icon: "heart.text.square").frame(minHeight: Theme.touch)
                }
            }
        }
    }

    private func row(_ icon: String, _ title: String, _ value: String, _ detail: String?) -> some View {
        MetricRow(systemImage: icon, title: title, value: value, detail: detail, tint: icon == "heart.fill" ? Theme.danger : Theme.mintText)
    }

    private func load() async {
        loading = true
        health = await HealthService.shared.health(for: start, end: end)
        loading = false
    }
}

/// 성장 탭의 수면·컨디션 카드.
struct SleepGrowthCard: View {
    let samples: [ActivitySample]
    let periodTitle: String
    @AppStorage(HealthPrefs.enabledKey) private var enabled = false
    @State private var pairs: [(sleepMinutes: Int, moodAfter: Int?)] = []
    @State private var loaded = false

    var body: some View {
        Card(tint: Theme.mintSoft) {
            CardHeader(title: "수면·컨디션", systemImage: "bed.double.fill")
            if !enabled {
                Text("Apple 건강을 연결하면 전날 밤 수면과 운동 후 기분을 같이 볼 수 있어요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                NavigationLink { HealthConnectView() } label: {
                    Label("Apple 건강 연결", icon: "heart.text.square").frame(minHeight: Theme.touch)
                }
            } else if !loaded {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                let comparison = SleepMoodComparison.compute(pairs)
                if pairs.isEmpty {
                    EmptyHint(text: "이 기간에는 건강 앱에 수면 기록이 없어요.", systemImage: "bed.double")
                } else {
                    let avg = pairs.map(\.sleepMinutes).reduce(0, +) / pairs.count
                    Text("하키 전날 평균 수면 \(minutesText(avg))").font(.headline).foregroundStyle(Theme.title)
                    if let s = comparison.sentence {
                        Text(s).font(.subheadline)
                    } else if let p = comparison.progress {
                        // 몇 번 안 모였어도 모인 사실은 보여 준다(빌드 144 피드백, 주기 카드와 같은 약속).
                        Text(p).font(.subheadline).foregroundStyle(Theme.title)
                    }
                    Text("기록을 나란히 놓은 거예요. 수면 때문이라고 말하는 건 아니에요.").font(.caption).foregroundStyle(Theme.inkSecondary)
                }
                Text(Insights.footnote(periodTitle: periodTitle, count: pairs.count, source: "수면: Apple 건강 · 기분: 직접 입력"))
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
            }
        }
        .task(id: "\(enabled)-\(samples.map(\.sessionID))") { loaded = false; await load() }
    }

    private func load() async {
        guard enabled, let first = samples.map(\.at).min(), let last = samples.map(\.at).max() else {
            pairs = []; loaded = true; return
        }
        let segments = (try? await HealthService.shared.sleepSegments(from: first.addingTimeInterval(-30 * 3600), to: last)) ?? []
        pairs = samples.compactMap { s in
            SleepAttribution.nightBefore(s.at, segments: segments).map { (sleepMinutes: $0.asleepMinutes, moodAfter: s.moodAfter) }
        }
        loaded = true
    }
}

/// 생리 주기: 따로 동의한 사람만. 켤 때 그 항목 권한만 따로 요청한다.
struct CycleConsentSection: View {
    @AppStorage(HealthPrefs.cycleKey) private var cycleEnabled = false
    @AppStorage(CycleFeature.key) private var cycleFeatureRaw = ""
    @State private var errorText: String?

    var body: some View {
        if CycleFeature(raw: cycleFeatureRaw).isVisible { section }
    }

    private var section: some View {
        Section {
            Toggle("생리 주기와 컨디션 같이 보기", isOn: Binding(get: { cycleEnabled }, set: { on in
                if on {
                    Task {
                        do { try await HealthService.shared.requestCycleAccess(); cycleEnabled = true }
                        catch { errorText = "권한 화면을 열지 못했어요." }
                    }
                } else { cycleEnabled = false }
            }))
            if let errorText { Text(errorText).font(.footnote).foregroundStyle(Theme.danger) }
        } header: {
            Text("생리 주기 (선택)")
        } footer: {
            Text("켜면 건강 앱의 생리 기록을 읽어 생리 기간에 탄 날의 피로도를 다른 날과 같이 보여요. 평소엔 가려 두고 '생리 기간 보기'를 누를 때만 보여요. 운동을 하라 말라 하는 건 아니에요. 리포트, 공유, AI 요약에는 절대 넣지 않아요.")
        }
    }
}

/// 성장 탭: 생리 기간과 피로도 비교 카드.
struct CycleGrowthCard: View {
    let sessions: [(at: Date, fatigue: Int?)]
    let periodTitle: String
    @AppStorage(HealthPrefs.enabledKey) private var enabled = false
    @AppStorage(HealthPrefs.cycleKey) private var cycleEnabled = false
    @AppStorage(CycleFeature.key) private var cycleFeatureRaw = ""
    @State private var comparison: CycleFatigueComparison?
    @Environment(\.scenePhase) private var scenePhase
    /// 처음엔 가려 둔다. 누를 때만 건강 앱을 읽어 보여 주고, 앱을 내렸다 오면 다시 가린다.
    @State private var revealed = false

    var body: some View {
        if enabled && cycleEnabled && CycleFeature(raw: cycleFeatureRaw).isVisible {
            Card(tint: Theme.mintSoft) {
                CardHeader(title: "주기와 컨디션", systemImage: "drop.fill")
                CycleRevealButton(revealed: $revealed)
                if !revealed {
                    Text("••••••").font(.subheadline.bold()).foregroundStyle(Theme.inkSecondary)
                        .accessibilityLabel("가려져 있어요")
                } else if let c = comparison {
                    if let s = c.sentence {
                        Text(s).font(.subheadline)
                    } else if let p = c.progress {
                        // 몇 번 안 모였어도 모인 사실은 보여 준다(빌드 144 피드백). 높다·낮다는 3번씩 모인 뒤에.
                        Text(p).font(.subheadline).foregroundStyle(Theme.title)
                            .accessibilityIdentifier("cycle-progress")
                    }
                    Text("피로도는 직접 고른 값이에요. 운동 강도를 정해 주지는 않아요.").font(.caption).foregroundStyle(Theme.inkSecondary)
                    Text(Insights.footnote(periodTitle: periodTitle, count: c.periodCount + c.otherCount, source: "생리: Apple 건강 · 피로도: 직접 입력"))
                        .font(.caption).foregroundStyle(Theme.inkSecondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .task(id: "\(revealed)-\(sessions.map(\.at))") { if revealed { await load() } else { comparison = nil } }
            .onChange(of: scenePhase) { _, p in if p != .active { revealed = false } }
        }
    }

    private func load() async {
        guard let first = sessions.map(\.at).min(), let last = sessions.map(\.at).max() else {
            comparison = CycleFatigueComparison.compute([]); return
        }
        let days = (try? await HealthService.shared.menstrualDays(from: first.addingTimeInterval(-86_400), to: last.addingTimeInterval(86_400))) ?? []
        let cal = Calendar.current
        comparison = CycleFatigueComparison.compute(sessions.map { (inPeriod: days.contains(cal.startOfDay(for: $0.at)), fatigue: $0.fatigue) })
    }
}

/// 심박 구간 막대(5칸). 구간별 분을 색으로.
struct HeartZoneBar: View {
    let seconds: [Int]
    let maxHR: Int
    private let colors: [Color] = Theme.heartZones

    var body: some View {
        let total = max(seconds.reduce(0, +), 1)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                AppIcon("waveform.path.ecg").foregroundStyle(Theme.danger).frame(width: 24)
                Text("심박 구간").font(.subheadline)
                Spacer()
                Text("최고 \(maxHR) 기준").font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { i in
                        if seconds[i] > 0 {
                            RoundedRectangle(cornerRadius: 3).fill(colors[i])
                                .frame(width: max(4, g.size.width * CGFloat(seconds[i]) / CGFloat(total)))
                        }
                    }
                }
            }
            .frame(height: 12)
            HStack(spacing: 6) {
                ForEach(0..<5, id: \.self) { i in
                    if seconds[i] >= 60 {
                        HStack(spacing: 3) {
                            Circle().fill(colors[i]).frame(width: 7, height: 7)
                            Text("\(HeartZones.titles[i]) \(seconds[i] / 60)분").font(.caption).foregroundStyle(Theme.inkSecondary)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("심박 구간: " + (0..<5).compactMap { seconds[$0] >= 60 ? "\(HeartZones.titles[$0]) \(seconds[$0] / 60)분" : nil }.joined(separator: ", "))
    }
}
