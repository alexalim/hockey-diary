import Foundation

/// 마하다를 어떻게 쓰는지. 하키 일기(기본) · 하키 시작 준비(입문 전) · 데일리 기록(하키 없이 일기·컨디션).
/// 모드는 '무엇을 보여 줄지'만 정한다. 바꿔도 기록은 지우지 않고, 다시 돌아오면 하키 기록이 그대로 보인다.
/// 화면은 `mode == …`를 흩어 쓰지 말고 `shows(_:)`에 묻는다(판단을 이 표 한 곳에 둔다).
public enum UseMode: String, CaseIterable, Sendable {
    case hockey, prestarter, daily

    /// UserDefaults(@AppStorage) 키.
    public static let key = "useMode"

    public var title: String {
        switch self {
        case .hockey: return "하키 일기"
        case .prestarter: return "하키 시작 준비"
        case .daily: return "데일리 기록"
        }
    }

    /// 설정에서 제목 아래 한 줄. 무엇을 얻는지로 적는다. 다른 모드 제목을 품지 않는다(화면 시험이 글자 포함으로 찾는다).
    public var detail: String {
        switch self {
        case .hockey: return "수업·경기·드릴 기록과 장비 관리를 다 써요"
        case .prestarter: return "첫 빙판까지 할 일을 차근차근 안내받아요"
        case .daily: return "하루 일기와 몸 상태 흐름을 중심으로 봐요"
        }
    }

    /// 저장된 글자 → 모드. 처음 한 번(raw가 비었을 때) 예전 '입문 전' 표시를 이어받는다.
    /// - raw가 비었고 예전 입문 전 표시가 켜져 있으면 하키 시작 준비.
    /// - 알맞은 raw가 있으면 그것.
    /// - 그 밖에는(모르는 값 포함) 하키 일기.
    public static func resolve(raw: String, legacyPrestarter: Bool) -> UseMode {
        if raw.isEmpty && legacyPrestarter { return .prestarter }
        return UseMode(rawValue: raw) ?? .hockey
    }

    /// 화면에 보일 수 있는 것들. 모드마다 켜고 끈다.
    public enum Feature: String, CaseIterable, Sendable {
        /// 하단 탭: 훈련 / 락커 / 컨디션 / 나.
        case trainingTab, lockerTab, conditionTab, meTab
        /// 수업·경기·자유 연습·드릴 같은 하키 기록 만들기.
        case hockeyEntries
        /// 경기 점수판.
        case scoreboard
        /// 팀(홈 바로 가기·팀 카드).
        case teams
        /// 홈 '다음 경기' 카드.
        case nextGame
        /// 홈 '빠른 시작'(기록·경기 리뷰·드릴).
        case hockeyQuickStart
        /// 하키 퀘스트(이달 빙판 목표 + 하키 주간 퀘스트).
        case hockeyQuests
        /// 스케이트 연마 점검.
        case sharpening
        /// '첫 빙판까지' 안내(기록이 없을 때만 실제로 보인다: FirstIce.isActive).
        case firstIce
        /// 성장 탭의 하키 그래프(추세·활동량·전후 기분·빙판·슛·골리·기술·연습).
        case hockeySkillCharts
        /// 건강 앱 운동을 하키 기록으로 남기기(아니면 그날 일기로).
        case workoutAsHockey
        /// 홈의 하키 실력 질문(초급·중급·고급).
        case levelQuestion
    }

    public func shows(_ f: Feature) -> Bool {
        switch f {
        case .conditionTab, .meTab:
            return self == .daily
        case .firstIce:
            return self == .prestarter
        case .trainingTab, .lockerTab, .hockeyEntries, .scoreboard, .teams, .nextGame, .hockeyQuickStart,
             .hockeyQuests, .sharpening, .hockeySkillCharts, .workoutAsHockey, .levelQuestion:
            return self != .daily
        }
    }
}
