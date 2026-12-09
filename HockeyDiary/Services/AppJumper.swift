import SwiftUI

/// "어디로 가라"는 안내문 옆 버튼이 실제로 그곳으로 데려가게 하는 통로.
/// 어느 화면이든 `@Environment(AppJumper.self)`로 받아 `go(_:)`를 부르면 RootView가 탭을 바꾸고 시트를 연다.
enum AppJump: Hashable {
    /// 탭만 바꾼다.
    case tab(RootView.Tab)
    /// 훈련 탭의 갈래(연습·경기·드릴)까지 고른다.
    case training(TrainingView.Branch)
    /// 기록 시트를 연다(열려 있던 시트는 닫고).
    case entry(NewEntry)
    /// 홈의 설정 시트를 연다.
    case settings
    /// 홈 탭으로 가서 그 안의 화면(팀·뭐할까)을 연다.
    case homeScreen(HomeScreen)
    /// 기록 탭을 그 날짜로 연다(달력도 그 달로).
    case recordDay(Date)
    /// 그날 기록 화면을 바로 연다(평소 타는 날 기록 알림). 그날 넘어온 운동이 있으면 그 운동으로, 없으면 최근 종류로 새 기록.
    case recordFor(Date)
}

/// 하단 메뉴에서 빠지고 홈에서 들어가는 화면.
enum HomeScreen: String, Hashable, Identifiable {
    case team, whatNow
    /// 입문 전 '첫 빙판까지'에서 가는 화면들.
    case explore, rinks, starterGear
    var id: String { rawValue }
}

@Observable
final class AppJumper {
    /// 요청. RootView가 처리하고 nil로 되돌린다.
    var request: AppJump?
    /// 훈련 탭이 다음에 보일 때 골라야 할 갈래.
    var pendingBranch: TrainingView.Branch?
    /// 홈이 설정 시트를 열어야 하는지.
    var pendingSettings = false
    /// 홈이 다음에 열어야 할 화면.
    var pendingHome: HomeScreen?
    /// 알림함을 닫은 뒤에 갈 곳. 알림함 시트가 완전히 닫히면(onDismiss) RootView가 보낸다.
    var afterInbox: AppJump?
    /// 기록 탭이 다음에 보일 때 골라야 할 날.
    var pendingDay: Date?

    func go(_ jump: AppJump) { request = jump }
}
