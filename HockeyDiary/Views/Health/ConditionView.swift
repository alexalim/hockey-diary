import SwiftUI
import SwiftData
import Charts
import HockeyCore

/// 컨디션 흐름: 잔 시간·안정 심박·심박 변이도·기분·힘듦·몸 상태를 날마다 한 줄로, 기간 그래프로 본다.
/// 항목은 사용자가 고른 것만 보여준다. 건강 값은 볼 때마다 다시 읽고 저장하지 않는다. 의료 판단은 하지 않는다.
struct ConditionView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppJumper.self) private var jumper: AppJumper?
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    @Query(sort: \DailyJournal.entryDate, order: .reverse) private var journals: [DailyJournal]
    @Query(sort: \BodyCheck.day, order: .reverse) private var checks: [BodyCheck]
    @AppStorage(HealthPrefs.enabledKey) private var healthOn = false
    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    @AppStorage(HealthPrefs.cycleKey) private var cycleStored = false
    @AppStorage(CycleFeature.key) private var cycleFeatureRaw = ""
    /// 켜 뒀어도 '생리 주기 칸 숨기기'를 골랐으면 안 보인다.
    private var cycleOn: Bool { CycleFeature.showsCycle(raw: cycleFeatureRaw, consent: cycleStored) }
    @Environment(\.scenePhase) private var scenePhase
    /// 생리 기간을 지금 보여 주는지. 켜 둔 사람도 처음엔 가린다(CycleRevealButton).
    @State private var cycleRevealed = false
    private var cycleShown: Bool { cycleOn && cycleRevealed }

    @State private var period: Period = .month
    @State private var metric: ConditionMetric = .sleep
    /// 사용자가 직접 칩을 골랐는지. 고른 뒤에는 자동으로 바꾸지 않는다.
    @State private var userPickedMetric = false
    @State private var days: [ConditionDay] = []
    @State private var loading = false
    /// 토글을 바꾸면 다시 읽게 하는 신호.
    @State private var prefsTick = 0
    @State private var errorText: String?

    private let cal = Calendar.current

    private var enabledMetrics: [ConditionMetric] { ConditionPrefs.enabledMetrics }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Picker("기간", selection: $period) {
                    ForEach([Period.week, .month, .quarter], id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                // 등급은 화면 전체의 요약이라 맨 위에 둔다.
                unusualCard
                chartCard
                todayBodyCard
                listCard
                settingsCard
                Text("여기 값은 내 기록이 어땠는지 보는 용도예요. 몸 상태를 진단하거나 운동을 하라 말라 하는 건 아니에요. 건강 값은 저장하지 않고, 리포트·공유·AI 요약에도 넣지 않아요.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("컨디션 흐름")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(period.rawValue)-\(prefsTick)-\(checks.count)-\(sessions.count)") { await load() }
        .onAppear { if !enabledMetrics.contains(metric), let first = enabledMetrics.first { metric = first } }
        .onChange(of: scenePhase) { _, p in if p != .active { cycleRevealed = false } }
    }

    // MARK: - 그래프

    private var shown: [ConditionDay] {
        guard let from = period.start(from: Date()) else { return days }
        return days.filter { $0.day >= cal.startOfDay(for: from) }
    }

    private var chartCard: some View {
        let list = shown
        let points = list.compactMap { d in metric.value(d).map { (day: d.day, value: $0) } }
        return Card {
            CardHeader(title: "흐름", systemImage: "waveform.path.ecg")
            if enabledMetrics.isEmpty {
                EmptyHint(text: "아래에서 볼 항목을 하나 이상 켜 주세요.")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(enabledMetrics, id: \.self) { m in
                            let on = metric == m
                            Button { metric = m; userPickedMetric = true } label: {
                                Text(m.title).font(.subheadline.weight(on ? .bold : .regular)).lineLimit(1).fixedSize()
                                    .padding(.horizontal, 12).frame(minHeight: 36)
                                    .foregroundStyle(on ? .white : Theme.title)
                                    .background(on ? Theme.mint : Theme.mintSoft, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                Text(metric.help).font(.caption).foregroundStyle(Theme.inkSecondary)
                if cycleOn { CycleRevealButton(revealed: $cycleRevealed) }
                if points.isEmpty {
                    EmptyHint(text: loading ? "불러오는 중…" : emptyReason,
                              link: !loading && !healthOn && [ConditionMetric.sleep, .restingHR, .hrv].contains(metric) ? EmptyLink("Apple 건강 연결하기") { HealthConnectView() } : nil)
                } else {
                    Chart {
                        if cycleShown {
                            ForEach(list.filter(\.period), id: \.day) { d in
                                RectangleMark(xStart: .value("시작", d.day), xEnd: .value("끝", cal.date(byAdding: .day, value: 1, to: d.day)!))
                                    .foregroundStyle(Theme.neonPink.opacity(0.10))
                            }
                        }
                        ForEach(points, id: \.day) { p in
                            if [.mood, .fatigue, .body].contains(metric) {
                                BarMark(x: .value("날", p.day, unit: .day), y: .value(metric.title, p.value))
                                    .foregroundStyle(Theme.mint)
                            } else {
                                LineMark(x: .value("날", p.day, unit: .day), y: .value(metric.title, p.value))
                                    .foregroundStyle(Theme.mint).interpolationMethod(.monotone)
                                PointMark(x: .value("날", p.day, unit: .day), y: .value(metric.title, p.value))
                                    .foregroundStyle(Theme.mint).symbolSize(18)
                            }
                        }
                        ForEach(list.filter(\.skated), id: \.day) { d in
                            PointMark(x: .value("날", d.day, unit: .day), y: .value("바닥", yFloor(points)))
                                .symbol(.triangle).symbolSize(26).foregroundStyle(Theme.neonPink)
                        }
                    }
                    .chartYScale(domain: yDomain(points))
                    // 기록이 며칠 없어도 고른 기간 전체를 날짜로 그린다(하루뿐이면 시각으로 펼쳐 막대 하나가 꽉 찼다, 빌드 145).
                    .chartXScale(domain: period.chartRange(now: Date()) ?? Date()...Date())
                    .chartXAxis { AxisMarks(values: xTicks) { _ in
                        AxisGridLine(); AxisValueLabel(format: .dateTime.month(.defaultDigits).day(), centered: false)
                    } }
                    .chartYAxis { AxisMarks(position: .leading) { v in
                        AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(metric.text(d)) } }
                    } }
                    .frame(height: 180)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(period.longTitle) \(metric.title) \(points.count)일 기록")
                    Legend(items: [.init(color: Theme.mint, title: metric.title),
                                   .init(color: Theme.neonPink, title: "하키 한 날", systemImage: "triangle.fill")]
                           + (cycleShown ? [.init(color: Theme.neonPink.opacity(0.3), title: "생리 기간")] : []))
                    if let avg = average(points) {
                        Text("\(period.longTitle) 평균 \(metric.text(avg)) · \(points.count)일 기록").font(.subheadline.bold()).foregroundStyle(Theme.title)
                    }
                }
            }
        }
    }

    /// 가로축 눈금: 기간 첫날부터 일정 간격. 오른쪽 끝에 너무 붙은 눈금은 이름이 '1…'로 잘려 뺀다.
    private var xTicks: [Date] {
        guard let r = period.chartRange(now: Date()) else { return [] }
        let step = period == .week ? 1 : (period == .month ? 7 : 30)
        var out: [Date] = [], d = r.lowerBound
        while let next = cal.date(byAdding: .day, value: step, to: d), d < r.upperBound {
            if r.upperBound.timeIntervalSince(d) >= Double(max(step, 2)) * 86_400 / 2 { out.append(d) }
            d = next
        }
        return out
    }

    private var emptyReason: String {
        switch metric {
        case .sleep, .restingHR, .hrv:
            if !healthOn { return "Apple 건강을 연결하면 볼 수 있어요." }
            if let errorText { return errorText }
            return "이 기간엔 건강 앱에 \(metric.title) 기록이 없어요. 워치를 차고 자면 기록이 생겨요."
        case .mood, .fatigue: return "활동을 기록할 때 운동 후 기분과 '얼마나 힘들었어요?'를 적으면 흐름이 보여요."
        case .body: return "홈이나 아래에서 '오늘 몸 상태'를 며칠 남기면 흐름이 보여요."
        }
    }

    private func average(_ pts: [(day: Date, value: Double)]) -> Double? {
        pts.isEmpty ? nil : pts.map(\.value).reduce(0, +) / Double(pts.count)
    }

    private func yDomain(_ pts: [(day: Date, value: Double)]) -> ClosedRange<Double> {
        switch metric {
        case .mood, .fatigue, .body: return 0...5
        default:
            let v = pts.map(\.value); let lo = v.min() ?? 0, hi = v.max() ?? 1
            let pad = max((hi - lo) * 0.2, 1)
            return max(0, lo - pad)...(hi + pad)
        }
    }

    private func yFloor(_ pts: [(day: Date, value: Double)]) -> Double { yDomain(pts).lowerBound }

    // MARK: - 이번 주 컨디션 등급 + 평소와 다른 점

    private func gradeTint(_ g: ConditionGrade) -> Color {
        switch g {
        case .unknown: return Theme.card
        case .usual: return Theme.mintSoft
        case .slightlyTired: return Theme.warningSoft
        case .rest: return Theme.dangerSoft
        }
    }

    private func gradeIcon(_ g: ConditionGrade) -> String {
        switch g {
        case .unknown: return "questionmark.circle"
        case .usual: return "checkmark.circle"
        case .slightlyTired: return "cloud"
        case .rest: return "bed.double"
        }
    }

    @ViewBuilder
    private var unusualCard: some View {
        let reading = ConditionTrack.reading(days, now: Date())
        Card(tint: gradeTint(reading.grade)) {
            HStack(spacing: 10) {
                Image(systemName: gradeIcon(reading.grade)).font(.title2).foregroundStyle(Theme.title)
                VStack(alignment: .leading, spacing: 2) {
                    Text("이번 주 컨디션").font(.caption).foregroundStyle(Theme.inkSecondary)
                    Text(reading.grade.title).font(.title3.bold()).foregroundStyle(Theme.title)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("condition-grade")
            switch reading.grade {
            case .unknown:
                if let p = reading.progress {
                    // 무엇이 모였고 몇 가지가 더 필요한지 이미 말하므로 일반 안내는 생략(같은 말 두 번).
                    Text(p).font(.subheadline).foregroundStyle(Theme.title).accessibilityIdentifier("condition-progress")
                } else {
                    Text("평소와 견주려면 잠·심박·피로도·오늘 몸 상태 중 두 가지 이상이 필요해요. 최근 1주와 그 앞 4주 기록이 쌓이면 알려 드릴게요.")
                        .font(.caption).foregroundStyle(Theme.inkSecondary)
                }
            case .usual:
                Text("최근 7일이 평소(그 앞 4주)와 비슷해요.").font(.caption).foregroundStyle(Theme.inkSecondary)
            case .slightlyTired, .rest:
                EmptyView()
            }
            if !reading.reasons.isEmpty {
                ForEach(reading.reasons, id: \.self) { Text("• \($0)").font(.subheadline).foregroundStyle(Theme.title) }
                Text("평소와 다른 점 개수로 정했어요(1개 조금 지친 편, 2개 이상 쉬어 가는 주). 최근 7일을 그 앞 4주와 비교한 거고, 이유는 본인이 가장 잘 알 거예요.").font(.caption).foregroundStyle(Theme.inkSecondary)
                // 여기선 하라·말라 하지 않는다. 오늘 무엇을 할지는 '뭐 할까'가 이 사실까지 보고 고른다.
                Button { jumper?.go(.homeScreen(.whatNow)) } label: {
                    Label("뭐 할까에서 오늘 할 것 보기", icon: "sparkles").frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
                .buttonStyle(CobaltButtonStyle())
                .accessibilityIdentifier("unusual-whatnow")
            }
        }
    }

    // MARK: - 오늘 몸 상태

    private var todayCheck: BodyCheck? { checks.first { cal.isDateInToday($0.day) } }

    @ViewBuilder
    private var todayBodyCard: some View {
        if ConditionPrefs.isOn(.body) {
            Card {
                CardHeader(title: "오늘 몸 상태", systemImage: "figure.stand", trailing: todayCheck.map { BodyWords.text($0.value) })
                BodyCheckRow(value: todayCheck?.value) { v in
                    BodyCheckStore.set(v, context: context)
                }
                Text(useMode.shows(.hockeyEntries) ? "하키 안 탄 날도 남겨 보세요. 1은 많이 처짐, 5는 아주 좋음." : "매일 남기면 흐름이 보여요. 1은 많이 처짐, 5는 아주 좋음.").font(.caption).foregroundStyle(Theme.inkSecondary)
            }
        }
    }

    // MARK: - 날마다 한 줄

    private var listCard: some View {
        let recent = Array(shown.sorted { $0.day > $1.day }.prefix(14))
        return Card {
            CardHeader(title: "날짜별 컨디션", systemImage: "list.bullet.rectangle")
            if recent.isEmpty {
                EmptyHint(text: "아직 보여 줄 날이 없어요.")
            }
            ForEach(recent, id: \.day) { d in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(d.day.formatted(.dateTime.month(.defaultDigits).day().weekday(.abbreviated))).font(.subheadline.bold()).foregroundStyle(Theme.title)
                        if d.skated { AppIcon("figure.hockey").font(.caption).foregroundStyle(Theme.neonPink) }
                        if cycleShown && d.period { AppIcon("drop.fill").font(.caption).foregroundStyle(Theme.neonPink.opacity(0.6)) }
                        Spacer()
                    }
                    HStack(spacing: 10) {
                        ForEach(enabledMetrics, id: \.self) { m in
                            if let v = m.value(d) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(m.title).font(.caption).foregroundStyle(Theme.inkSecondary)
                                    if m == .mood {
                                        MoodFace(level: Int(v), size: 18, label: Mood.label(Int(v)))
                                    } else {
                                        Text(m == .body ? BodyWords.short(Int(v)) : (m == .fatigue ? "\(Int(v))/5" : m.text(v)))
                                            .font(.caption.bold()).foregroundStyle(Theme.title)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                Divider()
            }
        }
    }

    // MARK: - 항목 고르기

    private var settingsCard: some View {
        Card {
            CardHeader(title: "볼 컨디션 항목 고르기", systemImage: "slider.horizontal.3")
            ForEach(ConditionMetric.allCases, id: \.self) { m in
                Toggle(isOn: Binding(get: { ConditionPrefs.isOn(m) }, set: { on in toggle(m, on) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.title).font(.subheadline)
                        Text(m.help).font(.caption).foregroundStyle(Theme.inkSecondary)
                    }
                }
            }
            if !healthOn {
                NavigationLink { HealthConnectView() } label: {
                    Label("Apple 건강 연결하기 (수면·심박)", icon: "heart.text.square.fill")
                }
            } else {
                CycleConsentToggle()
            }
            if let errorText { Text(errorText).font(.footnote).foregroundStyle(Theme.danger) }
        }
    }

    private func toggle(_ m: ConditionMetric, _ on: Bool) {
        if on && [.restingHR, .hrv].contains(m) && healthOn {
            Task {
                do { try await HealthService.shared.requestConditionAccess(); ConditionPrefs.set(m, true) }
                catch { errorText = "권한 화면을 열지 못했어요." }
                prefsTick += 1
            }
        } else {
            ConditionPrefs.set(m, on); prefsTick += 1
        }
        if !on, metric == m, let first = ConditionPrefs.enabledMetrics.first { metric = first }
    }

    // MARK: - 읽기

    private func load() async {
        loading = true; defer { loading = false }
        if healthOn && HealthService.shared.isAvailable { errorText = nil }
        days = await ConditionLoader.days(sessions: sessions, journals: journals, checks: checks, healthOn: healthOn, cycleOn: cycleOn)
        if !userPickedMetric, !days.contains(where: { metric.value($0) != nil }),
           let withData = enabledMetrics.first(where: { m in days.contains { m.value($0) != nil } }) {
            metric = withData
        }
    }
}

/// 컨디션 하루치들을 모은다: 기록(기분·피로도)·일기·오늘 몸 상태 + (켰으면) 건강 앱 값. 건강 값은 저장하지 않는다.
/// 컨디션 흐름과 홈(이번 주 컨디션 한 줄)이 같은 값으로 등급을 내게 한 곳에서 읽는다.
@MainActor
enum ConditionLoader {
    static func days(sessions: [Session], journals: [DailyJournal], checks: [BodyCheck],
                     healthOn: Bool, cycleOn: Bool, calendar cal: Calendar = .current) async -> [ConditionDay] {
        let today = cal.startOfDay(for: Date())
        let from = cal.date(byAdding: .day, value: -95, to: today)!   // 평소(4주) 비교까지 되게 넉넉히
        var map: [Date: ConditionDay] = [:]
        func at(_ d: Date) -> ConditionDay { map[d] ?? ConditionDay(day: d) }

        for s in sessions where s.startsAt >= from {
            let d = cal.startOfDay(for: s.startsAt); var c = at(d)
            c.skated = true
            if c.mood == nil { c.mood = s.moodAfter }
            if let f = s.fatigue { c.fatigue = max(c.fatigue ?? 0, f) }
            map[d] = c
        }
        for j in journals where j.entryDate >= from {
            let d = cal.startOfDay(for: j.entryDate); var c = at(d)
            if c.mood == nil { c.mood = j.mood }
            map[d] = c
        }
        for b in checks where b.day >= from {
            var c = at(cal.startOfDay(for: b.day)); c.body = b.value; map[c.day] = c
        }
        if healthOn && HealthService.shared.isAvailable {
            if ConditionPrefs.isOn(.sleep), let segs = try? await HealthService.shared.sleepSegments(from: from.addingTimeInterval(-12 * 3600), to: Date()) {
                for (d, m) in ConditionTrack.sleepByWakeDay(segs) where d >= from { var c = at(d); c.sleepMinutes = m; map[d] = c }
            }
            if ConditionPrefs.isOn(.restingHR), let hr = try? await HealthService.shared.dailyRestingHR(from: from, to: Date()) {
                for (d, v) in hr { var c = at(d); c.restingHR = v; map[d] = c }
            }
            if ConditionPrefs.isOn(.hrv), let hrv = try? await HealthService.shared.dailyHRV(from: from, to: Date()) {
                for (d, v) in hrv { var c = at(d); c.hrv = v; map[d] = c }
            }
            if cycleOn, let pd = try? await HealthService.shared.menstrualDays(from: from, to: Date()) {
                for d in pd { var c = at(d); c.period = true; map[d] = c }
            }
        }
        return map.values.sorted { $0.day < $1.day }
    }
}

/// '오늘 몸 상태' 1~5 말.
enum BodyWords {
    static let words = ["많이 처짐", "조금 처짐", "보통", "좋음", "아주 좋음"]
    static func text(_ v: Int) -> String { words[max(1, min(v, 5)) - 1] }
    static func short(_ v: Int) -> String { ["처짐", "조금 처짐", "보통", "좋음", "최고"][max(1, min(v, 5)) - 1] }
}

/// 1~5 버튼 한 줄. 같은 값을 다시 누르면 지운다.
struct BodyCheckRow: View {
    var value: Int?
    var onPick: (Int?) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { v in
                let on = value == v
                Button { onPick(on ? nil : v) } label: {
                    VStack(spacing: 2) {
                        Text("\(v)").font(.headline)
                        Text(BodyWords.short(v)).font(.caption)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(on ? .white : Theme.title)
                    .background(on ? Theme.mint : Theme.mintSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("몸 상태 \(BodyWords.text(v))")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

enum BodyCheckStore {
    /// 오늘 값을 바꾸거나(nil이면 지움) 새로 만든다. 하루에 하나.
    @MainActor
    static func set(_ value: Int?, on day: Date = Date(), context: ModelContext) {
        let d = Calendar.current.startOfDay(for: day)
        let all = (try? context.fetch(FetchDescriptor<BodyCheck>())) ?? []
        let mine = all.filter { Calendar.current.isDate($0.day, inSameDayAs: d) }
        if let v = value {
            if let first = mine.first { first.value = v; mine.dropFirst().forEach(context.delete) }
            else { context.insert(BodyCheck(day: d, value: v)) }
        } else {
            mine.forEach(context.delete)
        }
        context.saveOrReport()
    }
}

/// 생리 기간 보기/가리기. 은행 앱 잔액처럼 처음엔 가려 두고 눌러야 보인다.
/// 옆 사람이 화면을 봐도 바로 드러나지 않게. 쓰는 화면은 앱을 내렸다 오면 다시 가린다.
struct CycleRevealButton: View {
    @Binding var revealed: Bool
    var body: some View {
        Button { withAnimation { revealed.toggle() } } label: {
            // 아이콘은 지금 상태(가려짐 = 눈에 빗금, 보임 = 눈), 글은 누르면 할 일. 빌드 139까지 아이콘이 반대여서 헷갈렸다.
            Label(revealed ? "생리 기간 가리기" : "생리 기간 보기", icon: revealed ? "eye" : "eye.slash")
                .font(.footnote.weight(.semibold))
                .frame(minHeight: Theme.touch)
        }
        .buttonStyle(.borderless)
        .tint(Theme.accentText)
        .accessibilityIdentifier("cycle-reveal")
    }
}

/// 생리 주기 토글(건강 연결 뒤). 컨디션 화면과 건강 화면이 같이 쓴다.
struct CycleConsentToggle: View {
    @AppStorage(HealthPrefs.cycleKey) private var cycleEnabled = false
    @AppStorage(CycleFeature.key) private var cycleFeatureRaw = ""
    @State private var errorText: String?

    var body: some View {
        if CycleFeature(raw: cycleFeatureRaw).isVisible { toggle }
    }

    @ViewBuilder private var toggle: some View {
        Toggle(isOn: Binding(get: { cycleEnabled }, set: { on in
            if on {
                Task {
                    do { try await HealthService.shared.requestCycleAccess(); cycleEnabled = true }
                    catch { errorText = "권한 화면을 열지 못했어요." }
                }
            } else { cycleEnabled = false }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("생리 기간 같이 보기").font(.subheadline)
                Text("평소엔 가려 두고, '생리 기간 보기'를 누를 때만 그래프에 옅은 띠로 보여요. 리포트·공유·AI 요약엔 절대 안 넣어요.").font(.caption).foregroundStyle(Theme.inkSecondary)
            }
        }
        if let errorText { Text(errorText).font(.footnote).foregroundStyle(Theme.danger) }
    }
}
