import SwiftUI
import HockeyCore

/// 홈의 레벨 맞춤 추천 카드. 레벨마다 권하는 기술이 다르고, 고수·엘리트는 최근 경기 기록 요약도 보인다.
/// '추천' 표시를 붙인다(앱이 레벨에 맞춰 고른 것이라는 걸 알 수 있게).
struct LevelFocusCard: View {
    let focus: LevelHome.Focus
    /// 기록 전체(최신이 앞). 기술마다 수업에서 몇 번 배웠는지, 최근 30일 경기를 센다.
    let sessions: [Session]

    var body: some View {
        Card(tint: Theme.cobaltSoft.opacity(0.35)) {
            HStack(alignment: .firstTextBaseline) {
                Label(focus.title, icon: "star.fill").font(.headline).foregroundStyle(Theme.title)
                Spacer()
                Text("추천")
                    .font(.caption.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Theme.neonPink, in: Capsule())
                    .accessibilityHidden(true)   // 제목에 이미 '추천'이 있다
            }
            Text(focus.detail).font(.subheadline).foregroundStyle(Theme.inkSecondary)
            if focus.showsGameStats { gameStats }
            ForEach(focus.skills, id: \.self) { name in
                HStack(spacing: 6) {
                    Text(name).font(.subheadline.bold()).foregroundStyle(Theme.title)
                    SkillInfoButton(name: name)
                    Spacer()
                    let n = lessonCount(name)
                    Text(n == 0 ? "아직 안 배움" : "수업에서 \(n)번")
                        .font(.caption).foregroundStyle(n == 0 ? Theme.inkTertiary : Theme.inkSecondary)
                }
                .frame(minHeight: 36)
            }
        }
        .accessibilityIdentifier("home-level-focus")
    }

    private func lessonCount(_ skill: String) -> Int {
        sessions.filter { s in s.type == .lesson && s.learnings.contains { $0.skill?.name == skill } }.count
    }

    private var gameStats: some View {
        let since = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        let games = sessions.filter { $0.type.isGame && $0.startsAt >= since }
        let g = LevelHome.GameSummary(games: games.map { (goals: $0.goals, assists: $0.assists) })
        return HStack(spacing: 8) {
            stat("최근 30일 경기", "\(g.games)")
            stat("골", "\(g.goals)")
            stat("어시스트", "\(g.assists)")
            stat("경기당 포인트", g.pointsPerGameText)
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.bold()).foregroundStyle(Theme.title)
            Text(title).font(.caption2).foregroundStyle(Theme.inkSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
