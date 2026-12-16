import Foundation
import Observation
import HockeyCore

/// 사는 곳의 날씨·미세먼지. 전국 값이 든 파일 하나를 받아 고른 지역만 꺼내 쓴다.
/// 지역은 어디에도 보내지 않는다(주소가 누구에게나 같다). 지역을 안 골랐으면 아무것도 받지 않는다.
@MainActor
@Observable
final class OutdoorService {
    static let shared = OutdoorService()

    /// .github/workflows/outdoor-data.yml이 한 시간마다 바꿔 올린다.
    private static let source = URL(string: "https://raw.githubusercontent.com/alexalim/hockey-diary/outdoor-data/v1.json")!
    /// 이 시간 안에 받았으면 다시 받지 않는다.
    private static let keep: TimeInterval = 20 * 60

    private(set) var reading: Outdoor.Reading?
    private(set) var loading = false

    @ObservationIgnored private var snapshot: Outdoor.Snapshot?
    @ObservationIgnored private var fetchedAt: Date?
    /// 쿠키·캐시를 남기지 않는다.
    @ObservationIgnored private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    static var region: Outdoor.Region? {
        Outdoor.Region(rawValue: UserDefaults.standard.string(forKey: Outdoor.Region.storageKey) ?? "")
    }

    /// 화면이 보일 때·지역을 바꿀 때 부른다. 못 받으면 조용히 비워 둔다(추천은 날씨 없이도 나온다).
    func refresh(now: Date = Date()) async {
        guard Self.region != nil else { reading = nil; return }
        if !loading, fetchedAt.map({ now.timeIntervalSince($0) > Self.keep }) ?? true {
            loading = true
            defer { loading = false }
            if let (data, response) = try? await session.data(from: Self.source),
               (response as? HTTPURLResponse)?.statusCode == 200,
               let s = try? Outdoor.Snapshot.decode(data) {
                snapshot = s
                fetchedAt = now
            }
        }
        // 받는 사이 지역을 바꿨을 수 있어 지금 고른 곳으로 다시 꺼낸다.
        reading = Self.region.flatMap { r in snapshot.flatMap { Outdoor.reading($0, region: r, now: now) } }
    }
}
