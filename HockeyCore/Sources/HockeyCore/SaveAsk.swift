import Foundation

/// 새 기록을 저장하기 전에, 비어 있거나 앱이 짐작해 채운 칸을 자주 쓴 값으로 묻는다.
/// 빠른 기록에서는 장소·장비가 접혀 있어 지난 기록 값이 확인 없이 저장됐다. 묻는 것으로 확인을 받는다.
public enum SaveAsk {
    public enum Field: String, Sendable, Equatable { case rink, skate, opponent, lessonSkill }

    public struct Question: Equatable, Sendable, Identifiable {
        public var field: Field
        /// 고를 값(장소 이름·스케이트 id·상대 팀·기술 이름). 화면이 이름으로 바꿔 보여 준다.
        public var options: [String]
        public var id: String { field.rawValue }
    }

    /// 한 칸의 상태. nil로 넘기면 그 칸은 해당 없음(폰드·경기 아님·스케이트 1개 이하 등).
    public struct Slot: Equatable, Sendable {
        public var current: String
        /// 지난 기록·대표 스케이트로 앱이 짐작해 채웠고 사용자가 아직 확인하지 않은 값인지.
        public var guessed: Bool
        /// 지난 값들(최신이 앞).
        public var recent: [String]
        public init(current: String, guessed: Bool = false, recent: [String]) {
            self.current = current; self.guessed = guessed; self.recent = recent
        }
    }

    /// 최근 `window`개 값 중 2번 넘게 쓴 값. 많이 쓴 순, 같으면 최근에 쓴 순. 최대 `limit`개.
    public static func usual(_ newestFirst: [String], window: Int = 20, limit: Int = 3, minCount: Int = 2) -> [String] {
        let values = newestFirst.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(window)
        var count: [String: Int] = [:]
        var firstSeen: [String: Int] = [:]
        for (i, v) in values.enumerated() {
            count[v, default: 0] += 1
            if firstSeen[v] == nil { firstSeen[v] = i }
        }
        return count.filter { $0.value >= minCount }.keys
            .sorted { (count[$0]!, -firstSeen[$0]!) > (count[$1]!, -firstSeen[$1]!) }
            .prefix(limit).map { $0 }
    }

    /// 물을 질문들. 순서: 장소 → 스케이트 → 상대 팀 → 배운 기술.
    public static func questions(rink: Slot?, skate: Slot?, opponent: Slot?, lessonSkill: Slot?) -> [Question] {
        [(Field.rink, rink), (.skate, skate), (.opponent, opponent), (.lessonSkill, lessonSkill)].compactMap { field, slot in
            guard let slot else { return nil }
            let current = slot.current.trimmingCharacters(in: .whitespacesAndNewlines)
            guard current.isEmpty || slot.guessed else { return nil }
            var options = usual(slot.recent)
            if !current.isEmpty {
                options.removeAll { $0 == current }
                options = Array(([current] + options).prefix(3))
            }
            return options.isEmpty ? nil : Question(field: field, options: options)
        }
    }
}
