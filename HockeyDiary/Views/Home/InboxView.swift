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
                            .offset(x: 6, y: -5)
                    }
                }
        }
        .accessibilityLabel(unread.isEmpty ? "알림" : "알림, 새 알림 \(unread.count)개")
        .accessibilityIdentifier("inbox-bell")
    }
}

/// 알림함: 기록 안 한 운동·보낸 알림(팀 경기·기록 알림)·돌아보기·목표·배지·건강 연결 점검. 최근 것부터.
/// 열면 모두 읽음으로 바꾼다. 누르면 그 일로 바로 간다.
struct InboxView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppJumper.self) private var jumper: AppJumper?
    @Query(sort: \InboxEntry.at, order: .reverse) private var entries: [InboxEntry]
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    @AppStorage(UseMode.key) private var useMode: UseMode = .hockey
    private var nudge = WorkoutNudgeService.shared
    @State private var reviewing: PeriodReviewRule.Due?
    @State private var openedAt = Date()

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
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
        .sheet(item: $reviewing) { d in NavigationStack { PeriodReviewWriteView(due: d) } }
        // 연 순간 안 읽음 표시를 기억해 두고(이 화면에선 새 것으로 보이게) 모두 읽음으로 바꾼다.
        .onAppear { openedAt = Date(); InboxStore.markAllRead(context, now: openedAt) }
    }

    private func isNew(_ e: InboxEntry) -> Bool { e.readAt.map { abs($0.timeIntervalSince(openedAt)) < 2 } ?? true }

    /// 기록 안 한 운동이 그 뒤에 기록됐으면 '기록했어요'로 보여 준다(다시 묻지 않는다).
    private func handled(_ e: InboxEntry) -> Bool {
        guard e.kind == .workout, let id = e.workoutID else { return false }
        return !nudge.pending.contains { $0.id == id } && e.workoutEnd.map { Date().timeIntervalSince($0) < WorkoutNudge.lookback } == true
    }

    private func row(_ e: InboxEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AppIcon(icon(e.kind)).font(.title3).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(e.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                    if isNew(e) {
                        Text("새 알림").font(.caption2.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Theme.neonPink, in: Capsule())
                    }
                }
                Text(e.body).font(.caption).foregroundStyle(Theme.inkSecondary).fixedSize(horizontal: false, vertical: true)
                Text(handled(e) ? "기록했어요 · \(ElapsedText.since(e.at))" : ElapsedText.since(e.at))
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
        switch e.kind {
        case .workout:
            guard let w = e.workout, !handled(e) else { return }
            go(.entry(useMode.shows(.workoutAsHockey) ? .workout(w) : .journal(w.start)))
        case .teamReminder, .recordReminder:
            if let id = e.eventID.flatMap(UUID.init(uuidString:)) { go(.entry(.event(id))) } else { go(.tab(.home)) }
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

    private func go(_ j: AppJump) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { jumper?.go(j) }
    }
}
