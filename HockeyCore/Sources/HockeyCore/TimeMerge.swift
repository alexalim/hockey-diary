import Foundation

/// 시작·종료 구간.
public struct TimeSpan: Equatable, Sendable {
    public var start: Date
    public var end: Date

    public init(start: Date, end: Date) {
        self.start = min(start, end)
        self.end = max(start, end)
    }

    public var minutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }

    public func overlapSeconds(with other: TimeSpan) -> TimeInterval {
        max(0, min(end, other.end).timeIntervalSince(max(start, other.start)))
    }
}

/// 같은 활동을 여러 기기가 쟀을 때 시간을 한 번만 합산한다 (9.2, T04).
public enum TimeMerge {
    /// 겹치는 구간을 합집합으로 만든 뒤 총 분을 센다.
    public static func unionMinutes(_ spans: [TimeSpan]) -> Int {
        let sorted = spans.sorted { $0.start < $1.start }
        var total: TimeInterval = 0
        var current: TimeSpan?
        for span in sorted {
            if let cur = current, span.start <= cur.end {
                current = TimeSpan(start: cur.start, end: max(cur.end, span.end))
            } else {
                if let cur = current { total += cur.end.timeIntervalSince(cur.start) }
                current = span
            }
        }
        if let cur = current { total += cur.end.timeIntervalSince(cur.start) }
        return Int((total / 60).rounded())
    }

    /// 짧은 쪽 구간의 절반 이상이 겹치면 같은 활동일 가능성이 높아 병합 후보로 제안한다.
    /// 사용자 확인 전에는 아무것도 지우지 않는다.
    public static func isMergeCandidate(_ a: TimeSpan, _ b: TimeSpan, ratio: Double = 0.5) -> Bool {
        let shorter = min(a.end.timeIntervalSince(a.start), b.end.timeIntervalSince(b.start))
        guard shorter > 0 else { return false }
        return a.overlapSeconds(with: b) / shorter >= ratio
    }

    /// 이미 남긴 기록과 같은 활동인지. 짧은 쪽의 30% 이상 겹치면 같다고 본다('기록할까요?'와 워치 전달이 쓰는 기준).
    public static func isLogged(_ span: TimeSpan, in sessions: [TimeSpan]) -> Bool {
        sessions.contains { isMergeCandidate($0, span, ratio: 0.3) }
    }

    /// 시간이 거의 같아 두 번 남긴 것으로 보이는 기록 한 짝.
    public struct DuplicatePair: Equatable, Sendable {
        public let first: UUID
        public let second: UUID
        /// 순서가 바뀌어도 같은 이름. '둘 다 둘래요'를 기억하는 데 쓴다.
        public var id: String { [first.uuidString, second.uuidString].sorted().joined(separator: "+") }
    }

    /// 이미 저장된 기록 중 두 번 남긴 것 같은 첫 짝. 긴 쪽의 80%가 겹쳐야 한다
    /// (긴 수업 안에 짧은 경기를 따로 남긴 것을 중복이라고 하지 않게). kept는 둘 다 두기로 한 짝의 id.
    public static func duplicatePair(_ items: [(id: UUID, span: TimeSpan)], kept: Set<String>) -> DuplicatePair? {
        for (i, a) in items.enumerated() {
            for b in items.dropFirst(i + 1) {
                let longer = max(a.span.end.timeIntervalSince(a.span.start), b.span.end.timeIntervalSince(b.span.start))
                guard longer > 0, a.span.overlapSeconds(with: b.span) / longer >= 0.8 else { continue }
                let pair = DuplicatePair(first: a.id, second: b.id)
                if !kept.contains(pair.id) { return pair }
            }
        }
        return nil
    }
}
