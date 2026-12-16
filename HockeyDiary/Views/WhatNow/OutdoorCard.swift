import SwiftUI
import HockeyCore

/// '뭐 할까'의 날씨 카드. 지역을 고르면 지금 값과 한마디, 안 골랐으면 고르기만 보인다.
struct OutdoorCard: View {
    @AppStorage(Outdoor.Region.storageKey) private var regionRaw = ""
    @Environment(\.colorScheme) private var colorScheme
    private let service = OutdoorService.shared

    private var region: Outdoor.Region? { Outdoor.Region(rawValue: regionRaw) }

    var body: some View {
        Card {
            HStack {
                Label("날씨", icon: "sun.max.fill").font(.headline).foregroundStyle(Theme.title)
                Spacer()
                Picker("지역", selection: $regionRaw) {
                    Text(region == nil ? "지역 고르기" : "안 볼래요").tag("")
                    ForEach(Outdoor.Region.allCases, id: \.rawValue) { r in Text(r.title).tag(r.rawValue) }
                }
                .pickerStyle(.menu)
                .tint(Theme.accentText)
                .accessibilityIdentifier("outdoor-region")
            }
            if region == nil {
                Text("사는 지역을 고르면 나가기 좋은 날을 알려 드려요. 위치는 묻지 않고, 고른 시도의 대표 도시 좌표만 애플 날씨에 보내요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            } else if let r = service.reading {
                Text(r.outlook.reason).font(.subheadline.bold()).foregroundStyle(Theme.title)
                Text(r.text).font(.subheadline).foregroundStyle(Theme.title)
                credit
            } else {
                Text(service.loading ? "불러오는 중…" : "지금은 날씨를 가져오지 못했어요. 잠시 뒤에 다시 볼게요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("outdoor-card")
        .task(id: regionRaw) { await service.refresh() }
    }

    /// 애플 날씨 상표와 출처 링크(사용 조건). 상표 그림을 못 받아도 이름과 링크는 늘 보인다.
    private var credit: some View {
        HStack(spacing: 10) {
            AsyncImage(url: colorScheme == .dark ? service.credit?.dark : service.credit?.light) { $0.resizable().scaledToFit() } placeholder: {
                Text("\u{F8FF} Weather").font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            .frame(height: 14)
            .accessibilityLabel("Apple Weather")
            Link("날씨 자료 출처", destination: service.credit?.legal ?? Self.legalPage).font(.caption).tint(Theme.accentText)
        }
    }

    private static let legalPage = URL(string: "https://developer.apple.com/weatherkit/data-source-attribution/")!
}
