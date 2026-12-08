import Foundation
import HockeyCore

/// 별점 부탁 상태를 기기에 저장하고, 기록을 저장할 때마다 지금 물어볼지 알려 준다.
/// 판단 규칙은 HockeyCore의 AppRating(테스트 있음)에 있고, 실제 창은 화면에서 requestReview로 띄운다.
@MainActor
enum AppRater {
    private static let key = "appRatingState"

    /// 저장한 기록을 하나 세고, 지금 별점을 부탁할 차례면 true(물어본 것으로 함께 기록).
    static func noteSavedSession(now: Date = .now) -> Bool {
        #if targetEnvironment(simulator)
        // 시뮬레이터는 화면 테스트 전용이다. 창이 뜨면 다음 탭을 가로막아 테스트가 깨지므로 아예 묻지 않는다.
        return false
        #else
        let defaults = UserDefaults.standard
        var state = defaults.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(AppRating.State.self, from: $0) } ?? AppRating.State()
        state = AppRating.recordingSavedSession(state)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let ask = AppRating.shouldAsk(state, version: version, now: now)
        if ask { state = AppRating.asked(state, version: version, now: now) }
        defaults.set(try? JSONEncoder().encode(state), forKey: key)
        return ask
        #endif
    }
}
