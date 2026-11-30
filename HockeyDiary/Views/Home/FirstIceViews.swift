import SwiftUI
import SwiftData
import HockeyCore

/// 입문 전 홈 맨 위 카드: '첫 빙판까지' 다섯 단계. 줄을 누르면 그 단계로 가고 체크된다. 동그라미만 눌러 체크를 풀 수도 있다.
struct FirstIceCard: View {
    @AppStorage(FirstIce.doneKey) private var doneRaw = ""
    var open: (FirstIce.Step) -> Void

    var body: some View {
        let done = FirstIce.done(doneRaw)
        let next = FirstIce.next(done)
        Card {
            HStack(alignment: .firstTextBaseline) {
                CardHeader(title: "첫 빙판까지", systemImage: "sparkles")
                Spacer()
                Text("\(done.count)/\(FirstIce.Step.allCases.count)").font(.caption.bold()).foregroundStyle(Theme.accentText)
            }
            Text("아직 안 타 봤어도 괜찮아요. 하나씩 해 보면 첫 수업이 덜 낯설어요.")
                .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            ProgressView(value: Double(done.count), total: Double(FirstIce.Step.allCases.count)).tint(Theme.neonPink)
            VStack(spacing: 0) {
                ForEach(FirstIce.Step.allCases, id: \.rawValue) { s in
                    row(s, done: done.contains(s), isNext: s == next)
                    if s != FirstIce.Step.allCases.last { Divider().padding(.leading, 40) }
                }
            }
        }
    }

    private func row(_ s: FirstIce.Step, done: Bool, isNext: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { doneRaw = FirstIce.toggling(doneRaw, s) } label: {
                AppIcon(done ? "checkmark.circle.fill" : "circle", size: 24)
                    .foregroundStyle(done ? Theme.neonPink : Theme.inkTertiary)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "\(s.title) 했어요, 체크 풀기" : "\(s.title) 했다고 체크")
            Button {
                // 기록하기는 저장해야 끝난다(저장하면 이 카드 자체가 사라진다). 나머지는 가 보면 한 걸로 친다.
                if s != .firstSkate { doneRaw = FirstIce.marking(doneRaw, s) }
                open(s)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.title).font(.subheadline.bold())
                            .foregroundStyle(done ? Theme.inkSecondary : Theme.title)
                            .strikethrough(done, color: Theme.inkTertiary)
                        if isNext {
                            Text(s.detail).font(.caption).foregroundStyle(Theme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(s.action).font(.caption.bold()).foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Theme.neonPink, in: Capsule())
                                .padding(.top, 2)
                        }
                    }
                    Spacer(minLength: 0)
                    AppIcon("chevron.right", size: 12).foregroundStyle(Theme.inkTertiary).padding(.top, 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(s.title), \(s.action)")
        }
        .padding(.vertical, 8)
    }
}

/// 처음 장비: 먼저 살 것 · 신어 보고 살 것 · 빌려도 되는 것 · 나중에. 준비한 건 체크해 둔다.
struct StarterGearView: View {
    @AppStorage(StarterGear.readyKey) private var readyRaw = ""

    var body: some View {
        let ready = StarterGear.ready(readyRaw)
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("처음부터 다 살 필요 없어요").font(.headline).foregroundStyle(Theme.title)
                    Text("첫 체험·강습은 대부분 빌려서 시작해요. 몸에 바로 닿는 것부터 하나씩 준비하면 돼요.")
                        .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    Text("준비됨 \(ready.count)/\(StarterGear.all.count)").font(.caption.bold()).foregroundStyle(Theme.accentText)
                }
                .padding(.vertical, 4)
            }
            ForEach(StarterGear.order, id: \.rawValue) { plan in
                Section(plan.title) {
                    ForEach(StarterGear.items(plan)) { item in
                        let on = ready.contains(item.key)
                        Button { readyRaw = StarterGear.toggling(readyRaw, item.key) } label: {
                            HStack(alignment: .top, spacing: 10) {
                                AppIcon(on ? "checkmark.circle.fill" : "circle", size: 22)
                                    .foregroundStyle(on ? Theme.neonPink : Theme.inkTertiary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.subheadline.bold()).foregroundStyle(Theme.title)
                                    Text(item.why).font(.caption).foregroundStyle(Theme.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(item.name), \(on ? "준비됨" : "아직")")
                        .accessibilityHint("두 번 탭하면 준비 표시를 바꿔요")
                    }
                }
            }
            Section {
                Text("강습처·링크장마다 빌려주는 게 달라요. 첫 수업 전에 무엇을 빌릴 수 있는지 물어보세요. 장비를 사면 락커에 등록해 두세요.")
                    .font(.footnote).foregroundStyle(Theme.inkSecondary)
            }
        }
        .navigationTitle("처음 장비")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 처음 얼음에 선 날 기록. 일반 기록 화면(기술·장비·경기 칸)은 첫날엔 낯설어서, 첫날에 맞는 질문 몇 개만 묻는다.
/// 저장하면 강습/자유 스케이팅 기록 하나가 '처음 탄 날' 표시를 달고 생긴다(그 순간 홈의 입문 안내는 끝난다).
struct FirstSkateEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(FirstIce.doneKey) private var doneRaw = ""

    @State private var date = Date()
    @State private var withCoach = true
    @State private var rink = ""
    @State private var minutes = 60
    @State private var did: Set<FirstSkate.Milestone> = [.stand]
    @State private var falls = 0
    @State private var mood: Int?
    @State private var feeling = ""

    var body: some View {
        Form {
            Section {
                DatePicker("언제", selection: $date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                Picker("어떻게", selection: $withCoach) {
                    Text("강습에서").tag(true)
                    Text("자유 스케이팅").tag(false)
                }
                .pickerStyle(.segmented)
                TextField("어디서 (링크장 이름)", text: $rink)
                Stepper("얼음 위 \(minutes)분", value: $minutes, in: 10...180, step: 10)
            } header: {
                Text("처음 탄 날")
            }
            Section {
                ForEach(FirstSkate.Milestone.allCases, id: \.rawValue) { m in
                    Button {
                        if did.contains(m) { did.remove(m) } else { did.insert(m) }
                    } label: {
                        HStack {
                            AppIcon(did.contains(m) ? "checkmark.circle.fill" : "circle", size: 22)
                                .foregroundStyle(did.contains(m) ? Theme.neonPink : Theme.inkTertiary)
                            Text(m.title).foregroundStyle(Theme.title)
                        }
                    }
                    .accessibilityLabel("\(m.title), \(did.contains(m) ? "해 봤어요" : "아직")")
                }
            } header: {
                Text("오늘 해 본 것")
            } footer: {
                Text("못 해 본 것 중 맨 앞이 다음 목표가 돼요.")
            }
            Section {
                Stepper(falls == 0 ? "넘어진 횟수: 안 넘어졌어요" : "넘어진 횟수 \(falls)번", value: $falls, in: 0...50)
                MoodPicker(title: "타고 나서 기분", value: $mood)
                TextField("처음 서 본 느낌 한 줄", text: $feeling, axis: .vertical)
            } footer: {
                Text("다 비워 둬도 저장돼요. 첫날은 넘어진 횟수도 자랑이에요.")
            }
        }
        .navigationTitle("처음 탄 날")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("저장") { save() }.fontWeight(.semibold) }
        }
    }

    private func save() {
        let s = Session(type: withCoach ? .lesson : .freePractice, startsAt: date, minutes: minutes)
        context.insert(s)
        s.isFirstIce = true
        let r = rink.trimmingCharacters(in: .whitespacesAndNewlines)
        s.rinkName = r
        s.surface = .indoorRink
        s.moodAfter = mood
        s.learnedToday = FirstSkate.summary(done: did, falls: falls, feeling: feeling)
        s.nextGoal = FirstSkate.nextGoal(done: did)
        doneRaw = FirstIce.marking(doneRaw, .firstSkate)
        context.saveOrReport()
        dismiss()
    }
}
