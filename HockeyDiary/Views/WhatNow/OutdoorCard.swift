import SwiftUI
import HockeyCore

/// '뭐 할까'의 날씨·미세먼지 카드. 지역을 고르면 지금 값과 한마디, 안 골랐으면 고르기만 보인다.
struct OutdoorCard: View {
    @AppStorage(Outdoor.Region.storageKey) private var regionRaw = ""
    private let service = OutdoorService.shared

    private var region: Outdoor.Region? { Outdoor.Region(rawValue: regionRaw) }

    var body: some View {
        Card {
            HStack {
                Label("날씨·미세먼지", icon: "sun.max.fill").font(.headline).foregroundStyle(Theme.title)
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
                Text("사는 지역을 고르면 나가기 좋은 날과 미세먼지를 알려 드려요. 고른 지역은 아이폰 밖으로 나가지 않아요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            } else if let r = service.reading {
                if let outlook = r.outlook {
                    Text(outlook.reason).font(.subheadline.bold()).foregroundStyle(Theme.title)
                }
                if let w = r.weatherText { Text(w).font(.subheadline).foregroundStyle(Theme.title) }
                if let d = r.dustText { Text(d).font(.subheadline).foregroundStyle(Theme.title) }
                Text("날씨 기상청 · 미세먼지 한국환경공단 에어코리아(시도 평균). 검증 전 실시간 값이라 나중에 바뀔 수 있어요.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
            } else {
                Text(service.loading ? "불러오는 중…" : "지금은 날씨를 가져오지 못했어요. 잠시 뒤에 다시 볼게요.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("outdoor-card")
        .task(id: regionRaw) { await service.refresh() }
    }
}
