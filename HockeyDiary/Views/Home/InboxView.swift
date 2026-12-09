import SwiftUI
import SwiftData
import HockeyCore

/// 오른쪽 위 종 버튼. 안 읽은 알림 수를 빨간 숫자로 붙인다. 버튼 크기는 다른 막대 아이콘과 같다(28×28).
struct InboxBellButton: View {
    @Query(filter: #Predicate<InboxEntry> { $0.readAt == nil }) private var unread: [InboxEntry]
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            BarIcon(name: "bell.fill")
                .overlay(alignment: .topTrailing) {
                    if !unread.isEmpty {
                        Text(unread.count > 9 ? "9+" : "\(unread.count)")
                            .font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white)
                            .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                            .background(Theme.neonPink, in: Capsule())
                            .offset(x: 4, y: -2)
                    }
                }
                // 숫자가 아이콘 밖으로 나가는 만큼 버튼 자리를 넓힌다. 자리 밖은 툴바가 잘라 숫자 윗부분이 안 보였다(빌드 152 제보).
                .padding(4)
        }
        .accessibilityLabel(unread.isEmpty ? "알림" : "알림, 새 알림 \(unread.count)개")
        .accessibilityIdentifier("inbox-bell")
    }
}

/// 알림함: 기록 안 한 운동·보낸 알림(팀 경기·기록 알림)·돌아보기·목표·배지·건강 연결 점검. 최근 것부터.
/// 눌러 본 알림만 읽음이 된다(열기만 해선 안 바뀐다). 누르면 그 일로 바로 간다. '모두 읽음'으로 한꺼번에 바꿀 수도 있다.
struct InboxView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppJumper.self) private var jumper: AppJumper?
    @Query(sort: \InboxEntry.at, order: .reverse) private var entries: [InboxEntry]
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    private var nudge = WorkoutNudgeService.shared
    @State private var reviewing: PeriodReviewRule.Due?

    var body: some View {
        List {
            if entries.isEmpty {
                Text("아직 알림이 없어요. 기록 안 한 운동, 팀 경기·기록 알림, 돌아보기, 목표, 배지가 여기에 모여요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
            ForEach(entries) { e in
                Button { open(e) } label: { row(e) }
                    .buttonStyle(.plain)
            }
        }
        .navigationTitle("알림")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            if entries.contains(where: isNew) {
                ToolbarItem(placement: .primaryAction) { Button("모두 읽음") { InboxStore.markAllRead(context) } }
            }
        }
        .sheet(item: $reviewing) { d in NavigationStack { PeriodReviewWriteView(due: d) } }
    }

    private func isNew(_ e: InboxEntry) -> Bool { e.readAt == nil }

    /// 기록 안 한 운동이 그 뒤에 기록됐거나 '아니에요'로 넘겼으면 더는 묻지 않는다.
    private func handled(_ e: InboxEntry) -> Bool {
        guard e.kind == .workout, let id = e.workoutID else { return false }
        return !nudge.pending.contains { $0.id == id } && e.workoutEnd.map { Date().timeIntervalSince($0) < WorkoutNudge.lookback } == true
    }

    /// '아니에요'로 넘긴 운동인지(기록한 것과 구분해 보여 준다).
    private func skipped(_ e: InboxEntry) -> Bool { e.workoutID.map(nudge.wasSkipped) ?? false }

    private func stateText(_ e: InboxEntry) -> String {
        guard handled(e) else { return ElapsedText.since(e.at) }
        return (skipped(e) ? "넘긴 운동 · 눌러서 기록" : "기록했어요 · 눌러서 보기") + " · \(ElapsedText.since(e.at))"
    }

    private func row(_ e: InboxEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AppIcon(icon(e.kind)).font(.title3).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    // 안 읽은 건 굵게, 읽은 건 옅게.
                    Text(e.title).font(isNew(e) ? .subheadline.bold() : .subheadline).foregroundStyle(isNew(e) ? Theme.title : Theme.inkSecondary)
                    if isNew(e) {
                        Text("안 읽음").font(.caption2.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Theme.neonPink, in: Capsule())
                    }
                }
                Text(e.body).font(.caption).foregroundStyle(Theme.inkSecondary).fixedSize(horizontal: false, vertical: true)
                Text(stateText(e))
                    .font(.caption2).foregroundStyle(Theme.inkTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func icon(_ k: InboxRule.Kind) -> String {
        switch k {
        case .workout: return "figure.hockey"
        case .teamReminder: return "person.3.fill"
        case .recordReminder: return "bell.and.waves.left.and.right"
        case .healthCheck: return "heart.text.square"
        case .review: return "arrow.counterclockwise.circle"
        case .goalDue, .goalDone: return "flag.checkered"
        case .badge: return "medal.fill"
        }
    }

    /// 누르면 그 일로 간다.
    private func open(_ e: InboxEntry) {
        if e.readAt == nil { e.readAt = Date(); context.saveOrReport() }
        switch e.kind {
        case .workout:
            // 누름을 조용히 버리지 않는다(빌드 139: 기록한 운동을 누르면 아무 반응이 없었다).
            // 기록한 운동은 '기록' 탭에서 남긴 걸 보고, 넘긴 운동은 마음이 바뀌었을 수 있으니 기록 화면을 연다.
            if handled(e) && !skipped(e) { go(e.workoutStart.map(AppJump.recordDay) ?? .tab(.record)); return }
            guard let w = e.workout else { go(.tab(.record)); return }
            go(.entry(useMode.shows(.workoutAsHockey) ? .workout(w) : .journal(w.start)))
        case .teamReminder, .recordReminder:
            if let id = e.eventID.flatMap(UUID.init(uuidString:)) { go(.entry(.event(id))); return }
            // 평소 타는 날 기록 알림에는 일정이 없다. 홈으로만 보내면 누른 게 무시된 듯했다(빌드 152 제보) — 그날 기록을 연다.
            go(e.kind == .recordReminder ? .recordFor(e.at) : .tab(.home))
        case .review:
            if let d = e.reviewDue { reviewing = d }
        case .goalDue, .goalDone:
            go(.training(.drill))
        case .badge:
            go(.tab(.locker))
        case .healthCheck:
            go(.settings)
        }
    }

    /// 알림함 시트가 다 닫힌 뒤에 간다(RootView의 onDismiss). 시간을 재서 기다리면, 닫히는 중에 다음 시트를 띄워
    /// 조용히 무시될 수 있다.
    private func go(_ j: AppJump) {
        jumper?.afterInbox = j
        dismiss()
    }
}
