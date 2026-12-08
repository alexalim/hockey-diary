import Foundation

/// 잠금 화면·워치에 띄우는 실시간 카드(경기 점수판·연습 루틴)를 언제까지 두는지.
/// 끝내기를 잊은 카드가 몇 시간씩 남아, 워치 앱이 없는 워치가 그 카드를 띄울 때마다 설치 창을 다시 띄웠다(12-08 제보).
public enum LiveCard {
    /// 시작하고 이만큼 지나면 낡은 카드로 본다. 경기·연습은 길어야 두세 시간이다.
    public static let lifetime: TimeInterval = 4 * 3600

    /// 카드에 넘길 낡는 시각(시작 + lifetime).
    public static func staleDate(startedAt: Date) -> Date { startedAt.addingTimeInterval(lifetime) }

    /// 지금 이 카드를 내려야 하는지.
    public static func isStale(startedAt: Date, now: Date) -> Bool { now >= staleDate(startedAt: startedAt) }
}
