import SwiftUI
import HockeyCore

/// 설정 > 마하다 사용법. 내용은 AppHelp(HockeyCore)에 있다.
struct HelpView: View {
    var body: some View {
        List {
            ForEach(AppHelp.sections, id: \.title) { s in
                Section {
                    ForEach(s.items, id: \.title) { i in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(i.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                            Text(i.body).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Label(s.title, icon: s.icon)
                }
            }
        }
        .navigationTitle("마하다 사용법")
        .navigationBarTitleDisplayMode(.inline)
    }
}
