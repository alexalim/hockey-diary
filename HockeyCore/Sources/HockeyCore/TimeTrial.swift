import Foundation

/// 시간으로 재는 스케이팅 과제. 같은 과제를 가끔 다시 재서 기록이 줄어드는지 본다(짧을수록 좋다).
/// 팀 기초 측정에서 흔히 쓰는 과제를 혼자 잴 수 있게 골랐다.
public enum TimeTrial: String, CaseIterable, Sendable {
    case figure8, figure8Puck, transition, proAgility

    public var title: String {
        switch self {
        case .figure8: return "8자 크로스오버"
        case .figure8Puck: return "8자 크로스오버 (퍽 몰며)"
        case .transition: return "전진·후진 전환 왕복"
        case .proAgility: return "5-10-5 민첩성"
        }
    }

    /// 어떻게 재는지 한 줄.
    public var how: String {
        switch self {
        case .figure8: return "두 페이스오프 서클을 8자로 한 바퀴. 크로스오버로 돌아요."
        case .figure8Puck: return "같은 8자를 퍽을 몰면서. 퍽을 놓치면 다시 재요."
        case .transition: return "블루라인까지 전진, 돌아서 후진으로 골라인까지. 피벗 두 번."
        case .proAgility: return "가운데서 한쪽 5m, 반대쪽 10m, 다시 가운데. 매번 멈췄다 출발."
        }
    }

    public struct Record: Equatable, Sendable {
        public var seconds: Double
        public var at: Date
        public init(seconds: Double, at: Date) { self.seconds = seconds; self.at = at }
    }

    public struct Summary: Equatable, Sendable {
        public var best: Double
        public var latest: Double
        public var first: Double
        public var count: Int
        /// 최근 기록들(오래된 → 최근), 최대 8개. 작은 그래프용.
        public var recent: [Double]
    }

    /// 0 이하·말도 안 되는 값(10분 넘음)은 빼고 요약. 기록이 없으면 nil.
    public static func summary(_ records: [Record]) -> Summary? {
        let ok = records.filter { $0.seconds > 0 && $0.seconds < 600 }.sorted { $0.at < $1.at }
        guard let first = ok.first, let last = ok.last else { return nil }
        return Summary(best: ok.map(\.seconds).min()!, latest: last.seconds, first: first.seconds,
                       count: ok.count, recent: ok.suffix(8).map(\.seconds))
    }

    /// "12.4초". 소수 한 자리.
    public static func secondsText(_ s: Double) -> String { String(format: "%.1f초", s) }

    /// 처음과 견준 한 줄. 한 번만 쟀으면 다음에 다시 재 보라고.
    public static func changeText(_ s: Summary) -> String {
        guard s.count > 1 else { return "한 번 쟀어요. 몇 주 뒤에 다시 재 보세요." }
        let d = s.first - s.latest
        if abs(d) < 0.05 { return "처음과 같아요." }
        return d > 0 ? "처음보다 \(String(format: "%.1f", d))초 빨라졌어요." : "처음보다 \(String(format: "%.1f", -d))초 느려요. 컨디션 탓일 수도 있어요."
    }

    /// 방금 잰 기록이 개인 최고인가(이전 기록보다 짧다). 첫 기록은 최고로 치지 않는다.
    public static func isNewBest(_ seconds: Double, previous: [Record]) -> Bool {
        guard let s = summary(previous) else { return false }
        return seconds < s.best
    }
}
