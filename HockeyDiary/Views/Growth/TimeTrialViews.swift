import SwiftUI
import SwiftData
import Charts
import HockeyCore

/// 성장 탭: 시간 재기. 과제마다 최고·최근·처음 대비 변화와 작은 그래프. 짧을수록 좋다.
struct TimeTrialCard: View {
    @Query(sort: \TimeTrialRecord.at) private var records: [TimeTrialRecord]
    @State private var measuring: TimeTrial?

    var body: some View {
        Card {
            CardHeader(title: "시간 재기", systemImage: "stopwatch")
            Text("같은 과제를 몇 주마다 다시 재면 빨라졌는지 숫자로 보여요. 짧을수록 좋아요.")
                .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            ForEach(TimeTrial.allCases, id: \.self) { t in
                row(t)
                if t != TimeTrial.allCases.last { Divider() }
            }
        }
        .accessibilityIdentifier("time-trial-card")
        .sheet(item: $measuring) { t in NavigationStack { TimeTrialMeasureView(trial: t) } }
    }

    private func mine(_ t: TimeTrial) -> [TimeTrial.Record] { records.filter { $0.trialKey == t.rawValue }.map(\.record) }

    @ViewBuilder
    private func row(_ t: TimeTrial) -> some View {
        let s = TimeTrial.summary(mine(t))
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(t.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                Spacer()
                Button { measuring = t } label: {
                    Label("\(t.title) 재기", icon: "stopwatch").labelStyle(.iconOnly)
                        .frame(width: Theme.touch, height: 36)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("\(t.title) 재기")
            }
            if let s {
                Text("최고 \(TimeTrial.secondsText(s.best)) · 최근 \(TimeTrial.secondsText(s.latest)) · \(s.count)번")
                    .font(.footnote).foregroundStyle(Theme.title)
                Text(TimeTrial.changeText(s)).font(.caption).foregroundStyle(Theme.inkSecondary)
                if s.recent.count > 1 {
                    Chart(Array(s.recent.enumerated()), id: \.offset) { p in
                        LineMark(x: .value("번", p.offset), y: .value("초", p.element)).foregroundStyle(Theme.neonPink)
                        PointMark(x: .value("번", p.offset), y: .value("초", p.element)).foregroundStyle(Theme.neonPink).symbolSize(20)
                    }
                    .chartXAxis(.hidden)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 60)
                    .accessibilityLabel("\(t.title) 최근 \(s.recent.count)번 기록 그래프")
                }
            } else {
                Text(t.how).font(.caption).foregroundStyle(Theme.inkSecondary)
            }
        }
    }
}

extension TimeTrial: Identifiable { public var id: String { rawValue } }

/// 한 과제 재기: 스톱워치로 재거나 잰 시간을 직접 적는다.
struct TimeTrialMeasureView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TimeTrialRecord.at) private var records: [TimeTrialRecord]
    let trial: TimeTrial

    @State private var startedAt: Date?
    @State private var elapsed: Double?
    @State private var manual = ""
    @State private var savedBest = false
    @State private var saveFailed = false

    /// 저장할 값: 스톱워치로 잰 값이 먼저, 없으면 직접 적은 값.
    private var value: Double? {
        if let elapsed { return elapsed }
        return Double(manual.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        Form {
            Section { Text(trial.how).font(.subheadline) } header: { Text("어떻게 재요") }
            Section {
                TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                    let shown = startedAt.map { ctx.date.timeIntervalSince($0) } ?? elapsed ?? 0
                    Text(String(format: "%.1f", shown))
                        .font(.system(size: 56, weight: .bold, design: .rounded)).monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("\(String(format: "%.1f", shown))초")
                }
                Button {
                    if let s = startedAt { elapsed = Date().timeIntervalSince(s); startedAt = nil }
                    else { elapsed = nil; startedAt = Date() }
                } label: {
                    Text(startedAt == nil ? (elapsed == nil ? "스톱워치 시작" : "스톱워치 다시 시작") : "스톱워치 멈추기")
                        .frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
                .buttonStyle(PinkButtonStyle())
            } header: {
                Text("스톱워치")
            } footer: {
                Text("다른 사람이 재 주거나, 링크장 시계로 잰 시간은 아래에 적어도 돼요.")
            }
            Section {
                TextField("잰 시간(초), 예: 12.4", text: $manual)
                    .keyboardType(.decimalPad)
                    .disabled(elapsed != nil || startedAt != nil)
            } header: {
                Text("직접 적기")
            }
        }
        .navigationTitle(trial.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("저장") { save() }.fontWeight(.semibold)
                    .disabled(startedAt != nil || (value ?? 0) <= 0)
            }
        }
        .alert("개인 최고예요!", isPresented: $savedBest) {
            Button("확인") { dismiss() }
        } message: { Text("\(trial.title) \(TimeTrial.secondsText(value ?? 0)). 지금까지 중 가장 빨라요.") }
        .alert("저장하지 못했어요", isPresented: $saveFailed) {
            Button("확인", role: .cancel) {}
        } message: { Text("잰 시간은 그대로 있어요. 잠시 뒤 다시 눌러 주세요.") }
    }

    private func save() {
        guard let v = value, v > 0 else { return }
        let previous = records.filter { $0.trialKey == trial.rawValue }.map(\.record)
        let best = TimeTrial.isNewBest(v, previous: previous)
        context.insert(TimeTrialRecord(trial: trial, seconds: v))
        guard context.saveOrReport() else { saveFailed = true; return }
        if best { savedBest = true } else { dismiss() }
    }
}
