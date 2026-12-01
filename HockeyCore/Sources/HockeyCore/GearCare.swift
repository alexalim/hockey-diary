import Foundation

/// 연습 끝나고 매번 하는 장비 정리. 연마(가끔)와 달리 매번 하는 일이라 기록마다 체크한다.
/// 날을 닦지 않고 하드 커버를 씌워 두면 녹슬고, 장비를 가방에 둔 채면 냄새가 밴다.
public enum GearCare: String, CaseIterable, Sendable {
    case wipeBlades, dryGear, softGuards

    /// 체크 줄 글자. 무엇을 했는지가 보이게 쓴다.
    public var title: String {
        switch self {
        case .wipeBlades: return "날 물기 닦기"
        case .dryGear: return "장비 가방에서 꺼내 말리기"
        case .softGuards: return "날에 천 커버 씌우기"
        }
    }

    public var why: String {
        switch self {
        case .wipeBlades: return "물기가 남으면 날이 녹슬어요."
        case .dryGear: return "가방에 둔 채면 냄새가 배요."
        case .softGuards: return "딱딱한 커버는 물기를 가둬요. 보관은 천 커버로."
        }
    }

    /// 최근 기록(최신이 앞) 중 이 정리를 한 횟수. 체크를 한 번도 안 쓴 기록은 세지 않는다(안 쓴 사람을 '안 했다'로 보지 않게).
    public static func recentCount(_ item: GearCare, history: [[String]], last: Int = 10) -> (done: Int, of: Int) {
        let used = history.filter { !$0.isEmpty }.prefix(last)
        return (used.filter { $0.contains(item.rawValue) }.count, used.count)
    }

    /// "최근 10번 중 8번". 체크한 기록이 없으면 nil.
    public static func recentText(_ item: GearCare, history: [[String]], last: Int = 10) -> String? {
        let r = recentCount(item, history: history, last: last)
        return r.of == 0 ? nil : "최근 \(r.of)번 중 \(r.done)번"
    }
}
