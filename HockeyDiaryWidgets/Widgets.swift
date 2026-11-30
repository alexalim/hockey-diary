import WidgetKit
import SwiftUI
import ActivityKit

// MARK: - 색(앱 토큰과 같은 값)

enum WColor {
    static func hex(_ v: UInt32) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: 1)
    }
    static let cobalt = hex(0x00539C)   // 앱과 같은 프린세스 블루
    static let deepNavy = hex(0x172B4D)
    static let pink = hex(0xFF2D8C)
    static let ice = hex(0xE8F3FF)
    static let inkSecondary = hex(0x64748B)
    static let success = hex(0x197A61)
    static let hero = LinearGradient(colors: [cobalt, deepNavy], startPoint: .topLeading, endPoint: .bottomTrailing)
}

// MARK: - 타임라인

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: Date(), snapshot: .placeholder) }
    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: context.isPreview ? .placeholder : (SharedStore.load() ?? .placeholder)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snap = SharedStore.load() ?? .placeholder
        // 앱이 기록할 때마다 새로 고친다. 앱을 안 열어도 자정·새 주에 맞게 바뀌도록 앞으로 24시간을 한 시간 간격으로 미리 그려 둔다.
        let now = Date()
        let entries = (0..<24).map { h -> SnapshotEntry in
            let at = now.addingTimeInterval(Double(h) * 3600)
            return SnapshotEntry(date: at, snapshot: snap.aged(to: at))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - 이번 주 위젯

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "mahada.week", provider: SnapshotProvider()) { entry in
            WeekView(snap: entry.snapshot).containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("이번 주 하키")
        .description("이번 주 하키 한 날과 몇 주째 이어 가는지 보여 줘요.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

struct WeekView: View {
    @Environment(\.widgetFamily) private var family
    let snap: WidgetSnapshot
    private let labels = ["월", "화", "수", "목", "금", "토", "일"]

    var body: some View {
        switch family {
        case .accessoryCircular:
            if snap.isDaily {
                // 하루 기록: 이번 주 일기 쓴 날 / 7
                Gauge(value: Double(snap.weekCount), in: 0...7) {
                    AppIcon("book.fill")
                } currentValueLabel: {
                    Text("\(snap.weekCount)")
                }
                .gaugeStyle(.accessoryCircular)
            } else {
            Gauge(value: Double(min(snap.monthDone, snap.monthTarget)), in: 0...Double(max(snap.monthTarget, 1))) {
                AppIcon("figure.hockey")
            } currentValueLabel: {
                Text("\(snap.monthDone)")
            }
            .gaugeStyle(.accessoryCircular)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(snap.resting ? "쉬는 중" : "이번 주 \(snap.weekCount)\(snap.isDaily ? "일" : "회") · \(snap.streakWeeks)주 연속").font(.headline)
                dayRow(size: 14)
                if snap.isDaily {
                    Text(snap.dailyHeadline ?? "").font(.caption2)
                } else {
                    Text(snap.monthLeft == 0 ? "이달 목표 달성!" : "이달 \(snap.monthLeft)번 남았어요").font(.caption2)
                }
            }
        case .systemMedium:
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    header
                    dayRow(size: 24)
                    Text(line).font(.caption).foregroundStyle(WColor.inkSecondary)
                }
                // 이달 퀘스트·다음 경기는 하키 숫자라 하루 기록 위젯엔 두지 않는다.
                if !snap.isDaily {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("이달 퀘스트").font(.caption.bold()).foregroundStyle(WColor.inkSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(snap.monthDone)").font(.system(size: 28, weight: .bold)).foregroundStyle(WColor.deepNavy)
                        Text("/ \(snap.monthTarget)회").font(.caption).foregroundStyle(WColor.inkSecondary)
                    }
                    ProgressView(value: Double(min(snap.monthDone, snap.monthTarget)), total: Double(max(snap.monthTarget, 1))).tint(WColor.pink)
                    if let t = snap.nextEventTitle, let at = snap.nextEventAt {
                        Text("다음 경기 \(at.formatted(.dateTime.month(.defaultDigits).day().weekday(.abbreviated)))").font(.caption2).foregroundStyle(WColor.inkSecondary)
                        Text(t).font(.caption.bold()).foregroundStyle(WColor.deepNavy).lineLimit(1)
                    } else {
                        Text("\(snap.points)점 모았어요").font(.caption2).foregroundStyle(WColor.inkSecondary)
                    }
                }
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                header
                dayRow(size: 18)
                Spacer(minLength: 0)
                Text(line).font(.caption2).foregroundStyle(WColor.inkSecondary).lineLimit(2)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            AppIcon("flame.fill").foregroundStyle(snap.streakWeeks > 0 ? WColor.pink : WColor.inkSecondary)
            Text(snap.streakWeeks > 0 ? "\(snap.streakWeeks)주 연속" : (snap.dailyHeadline ?? "이번 주 하키")).font(.headline).foregroundStyle(WColor.deepNavy)
            Spacer(minLength: 0)
        }
    }

    private var line: String {
        if snap.resting { return "쉬는 중이에요. 돌아오면 이어서 해요." }
        if snap.isDaily {
            return snap.weekCount == 0 ? "오늘 하루를 한 줄 남겨 봐요." : "이번 주 일기 쓴 날 \(snap.weekCount)일"
        }
        if snap.weekCount == 0 { return "이번 주는 언제 타요?" }
        return "이번 주 \(snap.weekCount)회 · 이달 \(snap.monthLeft == 0 ? "목표 달성" : "\(snap.monthLeft)번 남음")"
    }

    private func dayRow(size: CGFloat) -> some View {
        HStack(spacing: size > 16 ? 6 : 3) {
            ForEach(0..<7, id: \.self) { i in
                let on = i < snap.weekDays.count && snap.weekDays[i]
                let today = i == snap.todayIndex
                VStack(spacing: 2) {
                    if size > 16 { Text(labels[i]).font(.system(size: 9)).foregroundStyle(today ? WColor.cobalt : WColor.inkSecondary) }
                    ZStack {
                        Circle().fill(on ? WColor.cobalt : WColor.ice)
                            .overlay(Circle().stroke(today ? WColor.cobalt : .clear, lineWidth: 1.5))
                        if on { AppIcon("checkmark").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white) }
                    }
                    .frame(width: size, height: size)
                }
            }
        }
    }
}

// MARK: - 루틴 실시간 활동

struct RoutineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RoutineActivityAttributes.self) { context in
            ActivityFamilySwitch(
                medium: lockScreen(context.attributes, context.state).padding(14),
                small: watchSmall(context.attributes, context.state))
                // iOS 26 잠금 화면은 카드를 유리 재질 위에 올린다. 완전 불투명 틴트는 그 합성과 어긋나
                // 카드 오른쪽 아래로 긴 유리 기둥이 남는 현상이 보고됐다(2026-11-19). 살짝 비치게 둔다.
                .activityBackgroundTint(WColor.deepNavy.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.routineName, icon: "figure.hockey").font(.caption).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(context.state.index)/\(context.state.total)").font(.caption.bold()).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.drillTitle).font(.headline).foregroundStyle(.white).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    big(context.state).font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(WColor.pink)
                }
            } compactLeading: {
                AppIcon("figure.hockey").foregroundStyle(WColor.pink)
            } compactTrailing: {
                big(context.state).font(.caption.bold().monospacedDigit()).foregroundStyle(.white).frame(maxWidth: 52)
            } minimal: {
                AppIcon("figure.hockey").foregroundStyle(WColor.pink)
            }
        }
        // 워치 스마트 스택에 따로 맞춘 화면을 쓴다. 없으면 다이내믹 아일랜드 조각을 늘어놓아 알아볼 수 없었다(빌드 82 피드백).
        .supplementalActivityFamilies([.small])
    }

    /// 워치 스마트 스택: 드릴 이름 한 줄, 큰 숫자, 몇 번째 드릴인지.
    private func watchSmall(_ a: RoutineActivityAttributes, _ s: RoutineActivityAttributes.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.drillTitle).font(.headline).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            big(s).font(.system(size: 30, weight: .black, design: .rounded)).foregroundStyle(WColor.pink)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("\(a.routineName) · \(s.index)/\(s.total)").font(.caption2).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }

    @ViewBuilder
    private func big(_ s: RoutineActivityAttributes.ContentState) -> some View {
        if s.isMinutes {
            if let end = s.endDate {
                Text(timerInterval: Date()...max(end, Date()), countsDown: true).monospacedDigit()
            } else {
                Text(String(format: "%d:%02d", s.secondsLeft / 60, s.secondsLeft % 60)).monospacedDigit()
            }
        } else {
            Text("\(s.count)/\(s.target)")
        }
    }

    private func lockScreen(_ a: RoutineActivityAttributes, _ s: RoutineActivityAttributes.ContentState) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(a.routineName) · \(s.index)/\(s.total)").font(.caption).foregroundStyle(.white.opacity(0.8))
                Text(s.drillTitle).font(.headline).foregroundStyle(.white).lineLimit(1)
                Text(s.skillName).font(.caption2).foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 8)
            // 큰 숫자는 크기를 못 박아 둔다. 시스템이 카드 밖까지 레이어를 늘리지 않게.
            big(s).font(.system(size: 36, weight: .black, design: .rounded)).foregroundStyle(WColor.pink)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: 96, height: 44, alignment: .trailing)
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
    }
}

/// 경기 점수판: 잠금 화면에 "펭귄스 3 : 2 베어스 · 2P"와 흐른 시간.
struct ScoreLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ScoreActivityAttributes.self) { context in
            ActivityFamilySwitch(
                medium: lockScreen(context.attributes, context.state).padding(14),
                small: watchSmall(context.attributes, context.state))
                // 누르면 앱의 마지막 화면이 아니라 점수판으로 바로 간다.
                .widgetURL(ScoreLiveActivity.openURL)
                // 루틴 카드와 같은 이유로 살짝 비치게 둔다(iOS 26 유리 합성).
                .activityBackgroundTint(WColor.deepNavy.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.teamName).font(.caption.bold()).foregroundStyle(.white).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.opponent).font(.caption.bold()).foregroundStyle(.white).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text("\(context.state.us) : \(context.state.them)").font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundStyle(WColor.pink).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.period).font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                }
            } compactLeading: {
                Text("\(context.state.us)").font(.caption.bold().monospacedDigit()).foregroundStyle(WColor.pink)
            } compactTrailing: {
                Text("\(context.state.them)").font(.caption.bold().monospacedDigit()).foregroundStyle(.white)
            } minimal: {
                Text("\(context.state.us):\(context.state.them)").font(.caption2.bold().monospacedDigit()).foregroundStyle(WColor.pink)
            }
            .widgetURL(ScoreLiveActivity.openURL)
        }
        // 워치 스마트 스택에 따로 맞춘 화면(빌드 82 피드백: 0과 0만 양 끝에 떠 있었다).
        .supplementalActivityFamilies([.small])
    }

    static let openURL = URL(string: "mahada://scoreboard")!

    /// 워치 스마트 스택: 팀 이름 한 줄, 큰 점수, 피리어드·흐른 시간.
    private func watchSmall(_ a: ScoreActivityAttributes, _ s: ScoreActivityAttributes.ContentState) -> some View {
        VStack(spacing: 2) {
            Text("\(a.teamName) vs \(a.opponent)").font(.caption2.bold()).foregroundStyle(.white.opacity(0.85))
                .lineLimit(1).minimumScaleFactor(0.7)
            Text("\(s.us) : \(s.them)").font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(WColor.pink)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 6) {
                Text(s.period).font(.caption2.bold()).foregroundStyle(.white)
                Text(timerInterval: a.startedAt...a.startedAt.addingTimeInterval(6 * 3600), countsDown: false)
                    .font(.caption2.monospacedDigit()).foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(8)
    }

    private func lockScreen(_ a: ScoreActivityAttributes, _ s: ScoreActivityAttributes.ContentState) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(a.teamName) vs \(a.opponent)").font(.caption).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(s.period).font(.caption.bold()).foregroundStyle(.white)
                    Text(timerInterval: a.startedAt...a.startedAt.addingTimeInterval(6 * 3600), countsDown: false)
                        .font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                }
            }
            Spacer(minLength: 8)
            // 큰 숫자는 크기를 못 박아 둔다. 시스템이 카드 밖까지 레이어를 늘리지 않게.
            Text("\(s.us) : \(s.them)").font(.system(size: 36, weight: .black, design: .rounded)).foregroundStyle(WColor.pink)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: 120, height: 44, alignment: .trailing)
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
    }
}

/// 실시간 활동 크기에 따라 화면을 고른다. small = 워치 스마트 스택, 그 밖 = 폰 잠금 화면.
struct ActivityFamilySwitch<Medium: View, Small: View>: View {
    @Environment(\.activityFamily) private var family
    let medium: Medium
    let small: Small

    var body: some View {
        if family == .small { small } else { medium }
    }
}

// 진입점은 반드시 이 묶음이어야 한다. 위젯 하나에 @main 을 붙이면 그 하나만 등록된다(scripts/check_widget_main.sh 가 막는다).
@main
struct MahadaWidgets: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        RoutineLiveActivity()
        ScoreLiveActivity()
    }
}
