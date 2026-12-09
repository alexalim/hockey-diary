import SwiftUI
import SwiftData
import HockeyCore

/// 훈련 탭 드릴 갈래: 집·비시즌 슛 개수. 이번 주·이번 달 합계와 종류별 개수, 자신감 평균.
struct ShotPracticeCard: View {
    @Query(sort: \DrillLog.at, order: .reverse) private var logs: [DrillLog]
    @State private var logging = false

    private var entries: [ShotPractice.Entry] {
        logs.map { .init(key: $0.drillKey, amount: $0.amount, at: $0.at, confidence: $0.confidence) }
    }

    var body: some View {
        let cal = Calendar.current
        let weekStart = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let monthStart = cal.dateInterval(of: .month, for: Date())?.start ?? Date()
        let week = ShotPractice.summary(entries, since: weekStart)
        let month = ShotPractice.summary(entries, since: monthStart)
        Card(tint: Theme.achievementSoft) {
            CardHeader(title: "슛 개수", systemImage: "target", trailing: month.total == 0 ? nil : "이번 달 \(month.total)개", iconColor: Theme.accentText)
            if month.total == 0 {
                Text("집이나 비시즌에 쏜 슛을 종류별로 세어 둬요. 몇 개 쐈는지가 쌓이면 손목이 달라져요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            } else {
                Text("이번 주 \(week.total)개 · \(week.days)일").font(.headline).foregroundStyle(Theme.title)
                Text(month.byType.map { "\($0.0.title) \($0.1)" }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                if let c = month.confidence {
                    Text("이번 달 자신감 평균 \(String(format: "%.1f", c)) / 5").font(.caption).foregroundStyle(Theme.inkSecondary)
                }
            }
            Button { logging = true } label: {
                Label("오늘 쏜 슛 적기", icon: "plus").frame(maxWidth: .infinity, minHeight: Theme.touch)
            }
            .buttonStyle(CobaltButtonStyle(color: Theme.gameInk))
            .accessibilityIdentifier("shot-practice-log")
        }
        .sheet(isPresented: $logging) { NavigationStack { ShotPracticeLogView() } }
    }
}

/// 오늘 쏜 슛 적기: 종류마다 개수(10개씩), 그날 자신감 하나.
struct ShotPracticeLogView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var counts: [ShotPractice: Int] = [:]
    @State private var confidence: Int?
    @State private var saveFailed = false

    private var total: Int { counts.values.reduce(0, +) }

    var body: some View {
        Form {
            Section {
                ForEach(ShotPractice.allCases, id: \.self) { t in
                    Stepper(value: Binding(get: { counts[t] ?? 0 }, set: { counts[t] = $0 }), in: 0...2000, step: 10) {
                        HStack {
                            Text(t.title)
                            Spacer()
                            Text("\(counts[t] ?? 0)개").bold().monospacedDigit()
                        }
                    }
                    .accessibilityLabel("\(t.title) \(counts[t] ?? 0)개")
                }
            } header: {
                Text("종류별 개수")
            } footer: {
                Text("10개씩 늘어요. 대충 세도 돼요.")
            }
            Section {
                ScalePicker(title: "오늘 잘 맞았나요?", low: "전혀", high: "아주 잘", value: $confidence)
                if let confidence { Text(ShotPractice.confidenceText(confidence)).font(.caption).foregroundStyle(Theme.inkSecondary) }
            } header: {
                Text("자신감")
            }
        }
        .navigationTitle("오늘 쏜 슛")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("저장") { save() }.fontWeight(.semibold).disabled(total == 0)
            }
        }
        .alert("저장하지 못했어요", isPresented: $saveFailed) {
            Button("확인", role: .cancel) {}
        } message: { Text("적은 개수는 그대로 있어요. 잠시 뒤 다시 눌러 주세요.") }
    }

    /// 종류마다 드릴 기록 한 줄(집 연습). 그래서 '최근 드릴'과 기술 연습량에도 그대로 보인다.
    private func save() {
        let now = Date()
        for t in ShotPractice.allCases {
            guard let n = counts[t], n > 0 else { continue }
            let log = DrillLog(customTitle: "슛 연습 · \(t.title)", skillName: t.skillName, unit: .reps, amount: n, at: now)
            log.drillKey = t.drillKey
            log.offIce = true
            log.confidence = confidence
            context.insert(log)
        }
        if context.saveOrReport() { dismiss() } else { saveFailed = true }
    }
}
