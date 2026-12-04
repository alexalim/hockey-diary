import Foundation

/// 첫 화면에서 묻는 '하키를 언제 처음 시작했는지'. 구간을 저장하면 해가 바뀌어도 그대로라 틀려지므로
/// 고른 구간을 대략의 시작 해로 바꿔 저장한다(구력은 볼 때마다 지금 해에서 뺀다).
public enum HockeyStart: String, CaseIterable, Sendable {
    case thisYear, oneToTwo, threeToFive, overFive

    /// UserDefaults 키(시작 해, Int. 0이면 모름).
    public static let yearKey = "profile.startYear"

    public var title: String {
        switch self {
        case .thisYear: return "올해 시작했어요"
        case .oneToTwo: return "1~2년 전에 시작했어요"
        case .threeToFive: return "3~5년 전에 시작했어요"
        case .overFive: return "5년도 더 전에 시작했어요"
        }
    }

    /// 구간의 대략적인 시작 해.
    public func startYear(now: Date = Date(), calendar: Calendar = .current) -> Int {
        let y = calendar.component(.year, from: now)
        switch self {
        case .thisYear: return y
        case .oneToTwo: return y - 1
        case .threeToFive: return y - 4
        case .overFive: return y - 6
        }
    }

    /// 저장된 시작 해 → 구간(고른 버튼을 다시 표시할 때).
    public static func bucket(startYear: Int, now: Date = Date(), calendar: Calendar = .current) -> HockeyStart? {
        guard startYear > 0 else { return nil }
        let n = calendar.component(.year, from: now) - startYear
        switch n {
        case ..<1: return .thisYear
        case 1...2: return .oneToTwo
        case 3...5: return .threeToFive
        default: return .overFive
        }
    }

    /// "구력 약 3년". 같은 저장값이라도 해가 지나면 늘어난다.
    public static func careerText(startYear: Int, now: Date = Date(), calendar: Calendar = .current) -> String {
        let n = calendar.component(.year, from: now) - startYear
        return n <= 0 ? "구력 1년 미만" : "구력 약 \(n)년"
    }
}

/// 하키를 얼마나 자주 하는지. 버튼 글자만 봐도 단위(일주일·한 달·1년)가 보이게 쓴다.
public enum PlayFrequency: String, CaseIterable, Sendable {
    case weekly3Plus, weekly1To2, monthly2To3, monthlyOnce, fewPerYear

    public static let key = "profile.frequency"

    public var title: String {
        switch self {
        case .weekly3Plus: return "일주일에 3번 이상"
        case .weekly1To2: return "일주일에 1~2번"
        case .monthly2To3: return "한 달에 2~3번"
        case .monthlyOnce: return "한 달에 1번쯤"
        case .fewPerYear: return "1년에 몇 번 (시즌 때만)"
        }
    }

    /// 이달 빙판 목표 기본값(대략 한 달에 타는 횟수).
    public var monthlyIceTarget: Int {
        switch self {
        case .weekly3Plus: return 12
        case .weekly1To2: return 6
        case .monthly2To3: return 3
        case .monthlyOnce, .fewPerYear: return 1
        }
    }

    /// 거의 매주 타는지. 아니면 주간 퀘스트에서 '하키 기록·탄 시간'을 뺀다.
    public var playsWeekly: Bool { self == .weekly3Plus || self == .weekly1To2 }

    /// 저장된 값 → 횟수(안 정했으면 nil).
    public static func stored(_ defaults: UserDefaults = .standard) -> PlayFrequency? {
        defaults.string(forKey: key).flatMap(PlayFrequency.init(rawValue:))
    }
}

public extension PlayerLevel {
    /// 첫 화면에서 실력을 스스로 고를 때 붙이는 설명. 구력은 따로 묻기 때문에 '할 수 있는 것'으로 적는다.
    var abilityText: String {
        switch self {
        case .starter: return "서고 멈추는 걸 익히는 중이에요"
        case .growing: return "크로스오버·뒤로 타기가 돼요"
        case .seasoned: return "경기를 꾸준히 뛰어요"
        case .expert: return "동호회 리그에서 손꼽혀요"
        case .elite: return "선수로 뛰었거나 그만큼 해요"
        }
    }
}

/// 생리 주기 칸을 보일지. 처음 설치 때 묻고 설정에서 바꾼다. 성별은 묻지 않는다(필요한 건 칸을 보일지뿐).
/// 숨기면 컨디션·건강·성장 화면의 생리 주기 칸(켜기 스위치·보기 버튼·비교 카드)이 모두 사라진다.
public enum CycleFeature: String, CaseIterable, Sendable {
    case unasked = "", shown = "on", hidden = "off"
    public static let key = "cycle.feature"

    /// 묻기 전(이 질문이 생기기 전에 설치한 사람)은 지금처럼 보인다. 숨기기를 고른 사람에게만 감춘다.
    public var isVisible: Bool { self != .hidden }

    public init(raw: String) { self = CycleFeature(rawValue: raw) ?? .unasked }

    /// 설정 스위치를 바꾼 뒤의 값. 숨기기는 보이는 것만 바꾸고 '생리 기간 같이 보기' 동의는 그대로 둔다
    /// (빌드 141: 끌 때 동의까지 지워서 다시 켜도 안 보였다).
    public static func toggled(on: Bool, consent: Bool) -> (raw: String, consent: Bool) {
        ((on ? CycleFeature.shown : .hidden).rawValue, consent)
    }

    /// 생리 기간을 실제로 읽고 보여 주는지: 칸을 숨기지 않았고 동의도 했을 때만.
    public static func showsCycle(raw: String, consent: Bool) -> Bool {
        consent && CycleFeature(raw: raw).isVisible
    }
}

/// 첫 화면(질문) 표시 규칙.
public enum Onboarding {
    public static let doneKey = "onboarding.done"

    /// 끝냈거나 건너뛰었으면 다시 안 띄운다. UI 시험은 `-skipOnboarding`으로 건너뛴다(첫 누름을 뺏기지 않게).
    public static func shouldShow(done: Bool, arguments: [String]) -> Bool {
        !done && !arguments.contains("-skipOnboarding")
    }
}
