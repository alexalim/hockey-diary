import CoreLocation
import Foundation
import Observation
import WeatherKit
import HockeyCore

/// 고른 지역의 날씨를 애플 날씨(WeatherKit)에서 받는다. 위치 권한은 묻지 않고 시도의 대표 도시 좌표만 보낸다.
/// 지역을 안 골랐으면 아무것도 요청하지 않는다.
@MainActor
@Observable
final class OutdoorService {
    static let shared = OutdoorService()

    /// 애플 날씨를 보이는 화면에 반드시 함께 두는 상표 그림과 출처 링크.
    struct Credit { let light: URL; let dark: URL; let legal: URL }

    /// 이 시간 안에 받았으면 다시 받지 않는다.
    private static let keep: TimeInterval = 30 * 60

    private(set) var reading: Outdoor.Reading?
    private(set) var credit: Credit?
    private(set) var loading = false

    @ObservationIgnored private var cache: (region: Outdoor.Region, at: Date, hours: [Outdoor.Hour])?

    static var region: Outdoor.Region? {
        Outdoor.Region(rawValue: UserDefaults.standard.string(forKey: Outdoor.Region.storageKey) ?? "")
    }

    /// 화면이 보일 때·지역을 바꿀 때 부른다. 못 받으면 비워 둔다(추천은 날씨 없이도 나온다).
    func refresh(now: Date = Date()) async {
        guard let region = Self.region else { reading = nil; return }
        if cache?.region != region { reading = nil }
        if cache.map({ $0.region != region || now.timeIntervalSince($0.at) > Self.keep }) ?? true {
            loading = true
            let hours = await Self.fetch(region, now: now)
            // 받는 사이 지역을 바꿨으면 새로 부른 쪽이 채운다.
            guard Self.region == region else { return }
            loading = false
            if let hours { cache = (region, now, hours) }
        }
        if credit == nil, let a = try? await WeatherService.shared.attribution {
            credit = Credit(light: a.combinedMarkLightURL, dark: a.combinedMarkDarkURL, legal: a.legalPageURL)
        }
        guard Self.region == region else { return }
        reading = cache.flatMap { $0.region == region ? Outdoor.reading($0.hours, now: now) : nil }
    }

    private static func fetch(_ region: Outdoor.Region, now: Date) async -> [Outdoor.Hour]? {
        let c = region.coordinate
        do {
            let hourly = try await WeatherService.shared.weather(
                for: CLLocation(latitude: c.latitude, longitude: c.longitude),
                including: .hourly(startDate: now.addingTimeInterval(-3600), endDate: now.addingTimeInterval(6 * 3600)))
            return hourly.map(hour)
        } catch {
            print("날씨를 받지 못함: \(error)")
            return nil
        }
    }

    private static func hour(_ h: HourWeather) -> Outdoor.Hour {
        let wet: Outdoor.Wet
        // 올 확률이 절반은 넘어야 비·눈으로 본다.
        if h.precipitationChance < 0.5 { wet = .none } else {
            switch h.precipitation {
            case .none: wet = .none
            case .rain: wet = .rain
            case .snow: wet = .snow
            default: wet = .mixed
            }
        }
        return Outdoor.Hour(at: h.date, temp: h.temperature.converted(to: .celsius).value,
                            sky: h.cloudCover < 0.3 ? .clear : h.cloudCover < 0.7 ? .partlyCloudy : .cloudy,
                            wet: wet, wind: h.wind.speed.converted(to: .metersPerSecond).value)
    }
}
