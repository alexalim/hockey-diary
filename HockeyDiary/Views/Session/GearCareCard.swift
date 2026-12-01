import SwiftUI
import SwiftData
import HockeyCore

/// 연습 끝나고 장비 정리 체크. 기록 저장 화면과 기록 상세에서 같이 쓴다. 누르면 바로 저장한다.
/// 줄마다 최근 몇 번 했는지 보여 준다(체크를 쓴 기록만 센다).
struct GearCareCard: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    let session: Session

    var body: some View {
        Card {
            CardHeader(title: "장비 정리", systemImage: "drop.triangle")
            Text("연습 끝나고 한 것에 체크해요.").font(.subheadline).foregroundStyle(Theme.inkSecondary)
            ForEach(GearCare.allCases, id: \.self) { item in
                let on = session.gearCare.contains(item.rawValue)
                Button { toggle(item) } label: {
                    HStack(spacing: 10) {
                        AppIcon(on ? "checkmark.circle.fill" : "circle", size: 22)
                            .foregroundStyle(on ? Theme.neonPink : Theme.inkTertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                            Text(item.why).font(.caption).foregroundStyle(Theme.inkSecondary)
                        }
                        Spacer()
                        if let t = GearCare.recentText(item, history: history) {
                            Text(t).font(.caption).foregroundStyle(Theme.inkTertiary)
                        }
                    }
                    .frame(minHeight: Theme.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(on ? "\(item.title) 했어요, 체크 풀기" : "\(item.title) 체크")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityIdentifier("gear-care")
    }

    private var history: [[String]] { sessions.map(\.gearCare) }

    private func toggle(_ item: GearCare) {
        if let i = session.gearCare.firstIndex(of: item.rawValue) {
            session.gearCare.remove(at: i)
        } else {
            session.gearCare.append(item.rawValue)
        }
        context.saveOrReport()
    }
}
