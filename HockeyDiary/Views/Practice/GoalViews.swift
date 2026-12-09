import SwiftUI
import SwiftData
import HockeyCore

/// 훈련 탭: 잴 수 있는 목표 하나. "엣지 연습 10분 · 3주 안에 9번"처럼 정하고, 기록에서 체크한 횟수로 진척을 본다.
struct GoalPlanCard: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PracticeGoal.createdAt) private var goals: [PracticeGoal]
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    @State private var creating = false
    @State private var confirmingStop = false

    var body: some View {
        // 노란 카드: 드릴 갈래에서 히어로(민트)·루틴(흰)·아카데미 사이 색을 나눈다(12-09).
        Card(tint: Theme.warningSoft) {
            if let g = GoalStore.active(goals) {
                let p = GoalStore.progress(g, sessions: sessions)
                CardHeader(title: "목표", systemImage: "flag.checkered", trailing: "\(g.deadline.formatted(.dateTime.month().day()))까지", iconColor: Theme.warning)
                Text(g.title).font(.title3.bold()).foregroundStyle(Theme.title)
                ProgressView(value: p.fraction).tint(p.status == .behind ? Theme.warning : Theme.neonPink)
                    .accessibilityHidden(true)
                Text(GoalPlan.text(p)).font(.subheadline.bold()).foregroundStyle(Theme.title)
                Text(GoalPlan.hint(p) + (p.status == .done || p.status == .missed ? "" : " 기록을 쓸 때 '목표'에 체크하면 세어져요."))
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                HStack {
                    Button { creating = true } label: { Label("새 목표 정하기", icon: "plus") }
                    Spacer()
                    if p.status != .done && p.status != .missed {
                        Button("목표 그만두기", role: .destructive) { confirmingStop = true }.font(.footnote)
                    }
                }
                .buttonStyle(.borderless)
                .confirmationDialog("'\(g.title)' 목표를 그만둘까요?", isPresented: $confirmingStop, titleVisibility: .visible) {
                    Button("목표 그만두기", role: .destructive) { g.closedAt = Date(); context.saveOrReport() }
                    Button("계속하기", role: .cancel) {}
                } message: { Text("체크한 기록은 그대로 남아요.") }
            } else {
                CardHeader(title: "목표", systemImage: "flag.checkered", iconColor: Theme.warning)
                Text("잴 수 있게 정하면 이뤘는지 보여요. 예: '엣지 연습 10분'을 3주 안에 9번.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                Button { creating = true } label: {
                    Label("목표 정하기", icon: "flag.fill").frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
                .buttonStyle(CobaltButtonStyle())
            }
        }
        .accessibilityIdentifier("goal-card")
        .sheet(isPresented: $creating) { NavigationStack { GoalCreateView() } }
    }
}

/// 목표 정하기: 무엇을 · 몇 번 · 몇 주 안에.
struct GoalCreateView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var target = 9
    @State private var weeks = 3

    private let examples = ["엣지 연습 10분", "크로스오버 양쪽 10바퀴", "백워드 C컷 왕복", "슛 50개"]
    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                TextField("무엇을 (예: 엣지 연습 10분)", text: $title)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(examples, id: \.self) { e in
                            Button(e) { title = e }.buttonStyle(.bordered).font(.footnote)
                        }
                    }
                }
            } header: {
                Text("무엇을")
            } footer: {
                Text("한 번에 할 양까지 적으면 했는지 판단하기 쉬워요.")
            }
            Section {
                Stepper("\(target)번", value: $target, in: 1...60)
                Picker("기간", selection: $weeks) {
                    ForEach(1...8, id: \.self) { Text("\($0)주 안에").tag($0) }
                }
            } header: {
                Text("몇 번 · 언제까지")
            } footer: {
                Text("\(GoalPlan.deadline(start: Date(), weeks: weeks).formatted(.dateTime.month().day().weekday(.abbreviated)))까지 \(target)번. 지금 진행 중인 목표가 있으면 그 목표는 닫혀요.")
            }
        }
        .navigationTitle("목표 정하기")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("정하기") {
                    GoalStore.start(title: trimmed, target: target, weeks: weeks, context: context)
                    dismiss()
                }
                .fontWeight(.semibold).disabled(trimmed.isEmpty)
            }
        }
    }
}
