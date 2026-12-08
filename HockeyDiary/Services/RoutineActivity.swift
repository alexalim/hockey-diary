import Foundation
import ActivityKit
import HockeyCore

/// 루틴 러너를 잠금 화면·다이내믹 아일랜드에 띄운다. 타이머는 끝나는 시각만 넘겨 시스템이 센다.
@MainActor
final class RoutineActivity {
    static let shared = RoutineActivity()
    private var activity: Activity<RoutineActivityAttributes>?
    /// 연습 중에 앱이 꺼지면 카드가 다음 실행까지 남는다. 시작 + 4시간에 낡은 카드로 표시한다(LiveCard).
    private var staleDate: Date?

    func start(routineName: String, state: RoutineActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        let attrs = RoutineActivityAttributes(routineName: routineName)
        let stale = LiveCard.staleDate(startedAt: Date())
        staleDate = stale
        activity = try? Activity.request(attributes: attrs, content: .init(state: state, staleDate: stale), pushType: nil)
    }

    func update(_ state: RoutineActivityAttributes.ContentState) {
        guard let activity else { return }
        let stale = staleDate
        Task { await activity.update(.init(state: state, staleDate: stale)) }
    }

    /// 앱을 켤 때 부른다. 켜자마자 진행 중인 루틴은 없으니 앱이 꺼진 사이 남은 카드를 모두 내린다.
    func endOrphans() {
        for a in Activity<RoutineActivityAttributes>.activities where a.id != activity?.id {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
