import SwiftUI
import SwiftData
import HockeyCore

/// 다이어리 (FR-07). 달력 + 날짜 타임라인 + 검색.
/// 기록 없는 날은 빈칸이며 기분이 나쁜 날로 보지 않는다 (3.3).
struct DiaryView: View {
    @Binding var newEntry: NewEntry?

    @Query(sort: \Session.startsAt, order: .reverse) private var allSessions: [Session]
    @Query(sort: \DailyJournal.entryDate, order: .reverse) private var journals: [DailyJournal]
    /// 데일리 기록 모드면 하키 기록을 이 화면(달력·타임라인·검색·연속 기록)에서 안 보여 준다. 지우지는 않는다.
    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    private var sessions: [Session] { useMode.shows(.hockeyEntries) ? allSessions : [] }
    /// 하키 필터는 하키 기록을 보여 주는 모드에서만.
    private var filters: [Filter] { useMode.shows(.hockeyEntries) ? Filter.allCases : [.all, .journal] }

    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    @State private var search = ""
    @AppStorage(RestPrefs.key) private var restJSON = "[]"
    private enum Filter: String, CaseIterable { case all = "전체", hockey = "하키", journal = "일기" }
    @State private var filter: Filter = .all

    private let calendar = Calendar.current
    @Environment(AppJumper.self) private var jumper: AppJumper?

    /// 알림함 같은 곳에서 '그날 보기'를 요청하면 그 날과 그 달을 고른다.
    private func consumeDay() {
        guard let d = jumper?.pendingDay else { return }
        selectedDay = calendar.startOfDay(for: d)
        month = calendar.dateInterval(of: .month, for: d)?.start ?? month
        filter = .all
        jumper?.pendingDay = nil
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScreenHeader(eyebrow: "", title: "기록", subtitle: "달력, 일기, 컨디션을 한눈에.")
                    .toolbar { BarAction(icon: "square.and.pencil", label: "일기 쓰기") { newEntry = .journal(selectedDay) } }
                if search.isEmpty {
                    streakCard
                    // 필터는 달력과 '이날' 카드 둘 다에 건다. 예전엔 아래 카드에만 걸려서(하루 기록 0~2개) 눌러도 바뀌는 게 안 보였다.
                    Picker("보기", selection: $filter) {
                        ForEach(filters, id: \.self) { f in Text(filterTitle(f)).tag(f) }
                    }
                    .pickerStyle(.segmented)
                    calendarCard
                    SectionHeader(title: "이날의 기록")
                    DayTimeline(day: selectedDay,
                                sessions: filter == .journal ? [] : sessionsOn(selectedDay),
                                journals: filter == .hockey ? [] : journalsOn(selectedDay),
                                filter: filter.rawValue,
                                hockeyEntries: useMode.shows(.hockeyEntries),
                                newEntry: $newEntry)
                    SectionHeader(title: "기록 도구")
                    HStack(spacing: 10) {
                        NavigationLink { ConditionView() } label: { tool("컨디션 흐름", "waveform.path.ecg") }.buttonStyle(.plain)
                        Button { newEntry = .journal(selectedDay) } label: { tool("한 줄 일기", "square.and.pencil") }.buttonStyle(.plain)
                    }
                } else {
                    searchResults
                }
            }
            .padding(.horizontal, Theme.screenPadding).padding(.vertical, 12)
        }
        .screenBackground()
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "일기·메모·기술 찾기")
        // 데일리 기록으로 바꾸면 '하키' 필터가 사라진다. 골라 둔 채면 전체로.
        .onChange(of: useMode) { _, _ in if !filters.contains(filter) { filter = .all } }
        .onAppear { consumeDay() }
        .onChange(of: jumper?.pendingDay) { _, _ in consumeDay() }
    }

    /// "하키 5": 보고 있는 달의 개수. 전체는 글자만.
    private func filterTitle(_ f: Filter) -> String {
        guard f != .all, let range = calendar.dateInterval(of: .month, for: month) else { return f.rawValue }
        let n = f == .hockey ? sessions.filter { range.contains($0.startsAt) }.count
                             : journals.filter { range.contains($0.entryDate) }.count
        return "\(f.rawValue) \(n)"
    }

    private func tool(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            AppIcon(symbol).foregroundStyle(Theme.accent)
            Text(title).font(.subheadline.bold()).foregroundStyle(Theme.title)
            Spacer()
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: Theme.touch)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    // MARK: - 주간 연속 기록

    @ViewBuilder
    private var streakCard: some View {
        let st = WeeklyStreak.compute(sessions.map(\.startsAt), rests: RestPrefs.ranges(restJSON), now: Date())
        if st.best > 0 {
            Card {
                HStack(spacing: 12) {
                    AppIcon("flame.fill").font(.title).foregroundStyle(st.current > 0 ? Theme.neonPink : Theme.inkTertiary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(st.current > 0 ? "\(st.current)주 연속 탔어요" : "이번 주에 한 번 타면 연속 기록이 다시 시작돼요")
                            .font(.headline).foregroundStyle(Theme.title)
                        Text(streakSubtitle(st)).font(.caption).foregroundStyle(Theme.inkSecondary)
                    }
                    Spacer()
                    if let m = st.milestone {
                        Text("\(m)주").font(.caption.bold())
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Theme.neonPink.opacity(0.15), in: Capsule())
                            .foregroundStyle(Theme.neonPink)
                            .accessibilityLabel("\(m)주 연속 배지")
                    }
                }
            }
        }
    }

    private func streakSubtitle(_ st: WeeklyStreak) -> String {
        if RestPrefs.isResting(restJSON) { return "쉬는 중이라 안 끊겨요. 최고 \(st.best)주" }
        if st.thisWeekPending { return "이번 주에 한 번 타면 이어져요. 최고 \(st.best)주" }
        return "한 주에 한 번이면 이어져요. 최고 \(st.best)주"
    }

    // MARK: - 달력

    private var calendarCard: some View {
        Card {
            HStack {
                Button { shiftMonth(-1) } label: { AppIcon("chevron.left").frame(width: Theme.touch, height: Theme.touch) }
                    .accessibilityLabel("이전 달")
                Spacer()
                Text(month.formatted(.dateTime.year().month(.wide))).font(.headline).foregroundStyle(Theme.title)
                Spacer()
                Button { shiftMonth(1) } label: { AppIcon("chevron.right").frame(width: Theme.touch, height: Theme.touch) }
                    .accessibilityLabel("다음 달")
            }
            let symbols = calendar.veryShortWeekdaySymbols
            let shifted = Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(Array(shifted.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.caption).foregroundStyle(Theme.inkSecondary)
                }
                ForEach(Array(gridDays.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day) } else { Color.clear.frame(height: 48) }
                }
            }
        }
    }

    private var gridDays: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: month)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: leading)
        for d in range {
            days.append(calendar.date(byAdding: .day, value: d - 1, to: month))
        }
        return days
    }

    private func dayCell(_ day: Date) -> some View {
        let daySessions = filter == .journal ? [] : sessionsOn(day)
        let dayJournals = filter == .hockey ? [] : journalsOn(day)
        let mood = dayJournals.compactMap(\.mood).first ?? daySessions.compactMap(\.moodAfter).first
        let selected = calendar.isDate(day, inSameDayAs: selectedDay)
        let isToday = calendar.isDateInToday(day)
        return Button {
            selectedDay = calendar.startOfDay(for: day)
        } label: {
            VStack(spacing: 2) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.caption.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Theme.accent : Theme.title)
                Group {
                    if let mood { MoodFace(level: mood, size: 18) } else { Color.clear.frame(width: 18, height: 18) }
                }
                Circle()
                    .fill(daySessions.first?.type.color ?? Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(selected ? Theme.cobaltSoft : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayLabel(day, sessions: daySessions.count, mood: mood, hasJournal: !dayJournals.isEmpty))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func dayLabel(_ day: Date, sessions: Int, mood: Int?, hasJournal: Bool) -> String {
        var parts = [day.formatted(.dateTime.month().day())]
        if sessions > 0 { parts.append("하키 \(sessions)개") }
        if hasJournal { parts.append("일기 있음") }
        if let mood { parts.append("기분 \(Mood.label(mood))") }
        if sessions == 0 && !hasJournal { parts.append("기록 없음") }
        return parts.joined(separator: ", ")
    }

    private func shiftMonth(_ delta: Int) {
        if let m = calendar.date(byAdding: .month, value: delta, to: month) { month = m }
    }

    private func sessionsOn(_ day: Date) -> [Session] {
        sessions.filter { calendar.isDate($0.startsAt, inSameDayAs: day) }.sorted { $0.startsAt < $1.startsAt }
    }

    private func journalsOn(_ day: Date) -> [DailyJournal] {
        journals.filter { calendar.isDate($0.entryDate, inSameDayAs: day) }
    }

    // MARK: - 검색

    private var searchResults: some View {
        let q = search
        // 기술·링크장·상대·태그는 이름이라 초성까지, 일기·메모 본문은 글자 그대로(띄어쓰기 무시).
        let js = journals.filter { j in SkillSearch.matches(q, names: j.tags, texts: [j.body]) }
        let ss = sessions.filter { s in
            SkillSearch.matches(q,
                                names: [s.rinkName, s.opponent] + s.learnings.map { $0.skill?.name ?? "" } + s.attempts.map { $0.skill?.name ?? "" },
                                texts: [s.learnedToday, s.wentWell, s.coachNotes, s.review, s.nextGoal] + s.learnings.map(\.feedback) + s.attempts.map(\.notes))
        }
        return VStack(spacing: 12) {
            if js.isEmpty && ss.isEmpty {
                Card { EmptyHint(text: "'\(q)' 검색 결과가 없어요.", systemImage: "magnifyingglass") }
            }
            if !ss.isEmpty {
                Card {
                    CardHeader(title: "하키 활동", systemImage: "figure.hockey", trailing: "\(ss.count)개")
                    ForEach(ss) { s in
                        NavigationLink { SessionDetailView(session: s) } label: { SessionRow(session: s) }.buttonStyle(.plain)
                    }
                }
            }
            if !js.isEmpty {
                Card {
                    CardHeader(title: "하루 일기", systemImage: "book", trailing: "\(js.count)개")
                    ForEach(js) { j in JournalRow(journal: j) }
                }
            }
        }
    }
}

/// 선택한 날짜의 일기·하키 활동·사진 타임라인 (3.3).
struct DayTimeline: View {
    let day: Date
    let sessions: [Session]
    let journals: [DailyJournal]
    /// "전체" · "하키" · "일기"
    var filter: String = "전체"
    /// 하키 기록 만들기를 권할지(데일리 기록 모드면 일기만).
    var hockeyEntries: Bool = true
    @Binding var newEntry: NewEntry?
    @AppStorage(DuplicateKept.storageKey) private var keptRaw = ""
    @State private var comparing: DuplicateSessions?

    /// 이날 시간이 거의 같은 기록 두 개(둘 다 두기로 한 짝은 빼고).
    private var duplicate: DuplicateSessions? {
        let alive = sessions.filter { !$0.isDeleted && $0.modelContext != nil }
            .sorted { ($0.startsAt, $0.createdAt) < ($1.startsAt, $1.createdAt) }
        guard let pair = TimeMerge.duplicatePair(alive.map { ($0.id, TimeSpan(start: $0.startsAt, end: $0.endsAt)) }, kept: DuplicateKept.parse(keptRaw)),
              let a = alive.first(where: { $0.id == pair.first }), let b = alive.first(where: { $0.id == pair.second }) else { return nil }
        return DuplicateSessions(id: pair.id, first: a, second: b)
    }

    var body: some View {
        Card {
            CardHeader(title: day.dayTitle, systemImage: "list.bullet.below.rectangle")
            if sessions.isEmpty && journals.isEmpty {
                switch filter {
                case "하키":
                    EmptyHint(text: "이날은 하키 기록이 없어요.",
                              action: EmptyAction(title: "하키 기록하기") { newEntry = .session(.lesson, DayTimeline.sameTime(on: day)) })
                case "일기":
                    EmptyHint(text: "이날은 일기가 없어요.")
                default:
                    if !hockeyEntries {
                        EmptyHint(text: "이날은 비어 있어요. 아래에서 한 줄 일기를 남겨 보세요.")
                    } else {
                    // 훈련 탭으로 보내면 고른 날짜를 잃어 오늘로 기록됐다. 이날 날짜로 바로 기록을 연다.
                    EmptyHint(text: "이날은 비어 있어요. 하키 기록이나 한 줄 일기를 남겨 보세요.",
                              action: EmptyAction(title: "하키 기록하기") { newEntry = .session(.lesson, DayTimeline.sameTime(on: day)) })
                    }
                }
            }
            ForEach(journals) { j in JournalRow(journal: j) }
            ForEach(sessions) { s in
                NavigationLink { SessionDetailView(session: s) } label: { SessionRow(session: s) }.buttonStyle(.plain)
            }
            if let d = duplicate {
                VStack(alignment: .leading, spacing: 4) {
                    Text("같은 시간 기록이 두 개 있어요").font(.subheadline.bold()).foregroundStyle(Theme.title)
                    Button { comparing = d } label: {
                        Label("비교하고 하나 남기기", icon: "square.on.square").font(.subheadline).frame(minHeight: Theme.touch)
                    }
                }
                .padding(.horizontal, 12).padding(.top, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.cobaltSoft, in: RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous))
            }
            // 일기 사진은 일기 카드 안에 폴라로이드로 들어가니 여기선 하키 사진만.
            let photos = sessions.flatMap(\.photos)
            if !photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack { ForEach(photos) { p in PhotoThumb(data: p.imageData, size: 64) } }
                }
            }
            if journals.isEmpty && filter != "하키" {
                Button { newEntry = .journal(day) } label: {
                    Label("일기 쓰기", icon: "pencil.and.scribble")
                        .font(.system(.subheadline, design: .rounded).bold())
                        .foregroundStyle(Theme.paperInk)
                        .frame(maxWidth: .infinity, minHeight: Theme.touch)
                        .background(Theme.paper, in: RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.compactCorner, style: .continuous).stroke(Theme.paperDot, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                        .overlay(alignment: .topLeading) { WashiTape(color: Theme.tapePink, angle: -8, width: 44).offset(x: 10, y: -8) }
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(item: $comparing) { d in NavigationStack { DuplicateCompareView(pair: d) } }
    }

    /// 고른 날짜에 지금 시각을 붙인다. 지난 날 기록이 오늘로 들어가지 않게.
    static func sameTime(on day: Date) -> Date {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return Date() }
        let now = cal.dateComponents([.hour, .minute], from: Date())
        return cal.date(bySettingHour: now.hour ?? 19, minute: now.minute ?? 0, second: 0, of: day) ?? day
    }
}

/// 일기 한 줄. 누르면 고치기.
struct JournalRow: View {
    let journal: DailyJournal
    @Environment(\.modelContext) private var context
    @State private var editing = false

    /// 이어 둔 하키 기록 이름. 그 기록을 지웠으면 nil.
    private var linkedTitle: String? {
        // #Predicate 대신 가져와서 거른다(Models.swift 규칙).
        guard let sid = journal.linkedSessionID else { return nil }
        return ((try? context.fetch(FetchDescriptor<Session>())) ?? []).first { $0.id == sid }?.title
    }

    var body: some View {
        Button { editing = true } label: { JournalNote(journal: journal, linkedTitle: linkedTitle) }
        .buttonStyle(.plain)
        .accessibilityHint("누르면 고치기")
        .sheet(isPresented: $editing) { NavigationStack { JournalEditorView(journal: journal) } }
    }
}
