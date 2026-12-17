import SwiftUI
import SwiftData
import HockeyCore

/// 시간이 거의 같은 기록 두 개.
struct DuplicateSessions: Identifiable {
    let id: String
    let first: Session
    let second: Session
}

/// '둘 다 둘래요'를 고른 짝. 이 아이폰에만 남긴다.
enum DuplicateKept {
    static let storageKey = "duplicate.kept"
    static func parse(_ raw: String) -> Set<String> { Set(raw.split(separator: ",").map(String.init)) }
    static func adding(_ id: String, to raw: String) -> String { parse(raw).union([id]).sorted().joined(separator: ",") }
}

/// 같은 시간 기록 두 개를 나란히 보고 하나를 남긴다. 앱이 어느 쪽이 맞다고 하지 않고, 고르기 전에는 아무것도 지우지 않는다.
struct DuplicateCompareView: View {
    let pair: DuplicateSessions

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var skates: [Skate]
    @Query private var shots: [ShotMark]
    @AppStorage(DuplicateKept.storageKey) private var keptRaw = ""
    @State private var keeping: Session?
    /// 지우는 중엔 지운 기록을 다시 그리지 않는다.
    @State private var closing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if !closing {
                    Text("적은 내용을 보고 남길 기록을 골라 주세요. 지우는 쪽의 사진은 남기는 기록으로 옮겨요.")
                        .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    card(pair.first, title: "첫 번째 기록", button: "첫 번째 기록 남기기", id: "keep-first")
                    card(pair.second, title: "두 번째 기록", button: "두 번째 기록 남기기", id: "keep-second")
                    Button("둘 다 둘래요") {
                        keptRaw = DuplicateKept.adding(pair.id, to: keptRaw)
                        dismiss()
                    }
                    .frame(minHeight: Theme.touch)
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("같은 시간 기록")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("닫기") { dismiss() } } }
        .alert("다른 기록은 지울까요?", isPresented: Binding(get: { keeping != nil }, set: { if !$0 { keeping = nil } }), presenting: keeping) { s in
            Button("하나 지우기", role: .destructive) { keep(s) }
            Button("돌아가기", role: .cancel) {}
        } message: { s in
            Text("\(s.id == pair.first.id ? "두 번째" : "첫 번째") 기록의 메모와 기술, 장비 시간, 슛 위치가 지워져요. 지우면 되돌릴 수 없어요.")
        }
    }

    private func card(_ s: Session, title: String, button: String, id: String) -> some View {
        Card {
            CardHeader(title: title, systemImage: s.type.systemImage)
            Text("\(s.title) · \(s.startsAt.timeTitle) · \(minutesText(s.minutes))").font(.subheadline.bold()).foregroundStyle(Theme.title)
            let lines = details(s)
            if lines.isEmpty {
                Text("따로 적은 내용이 없어요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
            ForEach(lines, id: \.0) { name, value in
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.caption).foregroundStyle(Theme.inkSecondary)
                    Text(value).font(.subheadline).foregroundStyle(Theme.title)
                }
            }
            Button { keeping = s } label: { Text(button).frame(maxWidth: .infinity, minHeight: Theme.touch) }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(id)
        }
    }

    /// 적은 것만 보인다. 지우면 사라질 내용이 빠지지 않게 기록의 칸을 모두 본다.
    private func details(_ s: Session) -> [(String, String)] {
        var out: [(String, String)] = []
        func add(_ name: String, _ parts: [String?], separator: String = " · ") {
            let text = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: separator)
            if !text.isEmpty { out.append((name, text)) }
        }
        func count(_ name: String, _ n: Int?) -> String? { n.map { "\(name) \($0)" } }
        add("배운 기술", s.learnings.map { l in [l.skill?.name ?? "", l.feedback].filter { !$0.isEmpty }.joined(separator: ": ") })
        add("써 본 기술", s.attempts.map { a in [a.skill?.name ?? "", a.notes].filter { !$0.isEmpty }.joined(separator: ": ") })
        add("오늘의 배움", [s.learnedToday])
        add("잘한 것", [s.wentWell])
        add("코치 말", [s.coachNotes])
        add("다음 목표", [s.nextGoal])
        add("경기 메모", [s.review])
        var score: String?
        if let f = s.scoreFor, let a = s.scoreAgainst { score = "\(f):\(a)" }
        let opponent: String? = s.opponent.isEmpty ? nil : "상대 \(s.opponent)"
        add("경기", [opponent, score, s.position])
        add("경기 숫자", [count("골", s.goals), count("어시스트", s.assists), count("+/-", s.plusMinus), count("페널티(분)", s.penaltyMinutes),
                       count("세이브", s.saves), count("실점", s.goalsAgainst)])
        add("스스로 매긴 점수", [s.selfRating.map { "\($0)점" }])
        add("목표", [s.goalID == nil ? nil : "이어 둔 목표가 있어요"])
        add("기분", [s.moodBefore.map { "운동 전 \(Mood.label($0))" }, s.moodAfter.map { "운동 후 \(Mood.label($0))" }, count("힘듦", s.fatigue)])
        add("장소", [s.surface == .unknown ? nil : s.surface.title, s.rinkName, s.iceFeel?.title, s.weatherMemo])
        add("장비", s.usages.map { u in skates.first { $0.id == u.skateID }.map { "\($0.brand) \($0.model)" } })
        add("장비 정리", [s.gearCare.isEmpty ? nil : "\(s.gearCare.count)가지 했어요"])
        add("워치로 잰 것", EffortSummary(shifts: s.shifts, onIceMinutes: s.onIceMinutes, distanceMeters: s.distanceMeters).lines)
        let shotCount = shots.filter { $0.sessionID == s.id }.count
        add("슛 위치", [shotCount > 0 ? "\(shotCount)개" : nil])
        add("사진", [s.photos.isEmpty ? nil : "\(s.photos.count)장"])
        return out
    }

    private func keep(_ s: Session) {
        // 화면을 먼저 닫고 지운다(지운 기록을 다시 그리다 멈추는 것 방지. 기록 상세의 지우기와 같은 방식).
        let extra = s.id == pair.first.id ? pair.second : pair.first, ctx = context
        closing = true
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { DiaryStore.keepOne(s, removing: extra, context: ctx) }
    }
}
