import SwiftUI
import PhotosUI
import UIKit

/// 시스템 사진 선택기로 고른 사진만 받는다. 앨범 전체 권한을 요청하지 않는다 (FR-08, T10).
/// 앱에는 축소본을 복사해 두고, 지워도 사진 앱 원본은 건드리지 않는다.
struct PhotoPickerRow: View {
    /// 이미 저장된 사진
    var existing: [PhotoAsset]
    /// 저장에서 뺄 기존 사진 id
    @Binding var removedIDs: Set<UUID>
    /// 새로 고른 사진(아직 저장 전)
    @Binding var added: [Data]

    @State private var items: [PhotosPickerItem] = []
    @State private var loading = false
    /// 고른 사진 중 못 불러온 장수(iCloud에서 못 받음·읽을 수 없는 형식). 0이면 안내 없음.
    @State private var failedCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    let kept = existing.filter { !removedIDs.contains($0.id) }
                    ForEach(Array(kept.enumerated()), id: \.element.id) { n, photo in
                        thumb(photo.imageData, number: n + 1) { removedIDs.insert(photo.id) }
                    }
                    ForEach(Array(added.enumerated()), id: \.offset) { index, data in
                        thumb(data, number: kept.count + index + 1) { added.remove(at: index) }
                    }
                    PhotosPicker(selection: $items, maxSelectionCount: 6, matching: .images) {
                        VStack(spacing: 4) {
                            AppIcon(loading ? "hourglass" : "photo.badge.plus").font(.title3)
                            Text("사진").font(.caption)
                        }
                        .frame(width: 72, height: 72)
                        .foregroundStyle(Theme.accent)
                        .background(Theme.cobaltSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .accessibilityLabel("사진 추가")
                }
            }
            Text("사진은 앱 안에 따로 저장돼요. 여기서 지워도 사진 앱 원본은 그대로예요.")
                .font(.caption).foregroundStyle(Theme.inkSecondary)
        }
        .onChange(of: items) { _, newItems in
            guard !newItems.isEmpty else { return }
            loading = true
            Task {
                var failed = 0
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let small = ImageShrinker.jpeg(from: data) {
                        added.append(small)
                    } else {
                        failed += 1
                    }
                }
                items = []
                loading = false
                // 예전엔 못 불러온 사진이 말없이 빠졌다(스티커·팀 로고는 알려 줬다).
                failedCount = failed
            }
        }
        .alert("사진 \(failedCount)장을 불러오지 못했어요", isPresented: Binding(get: { failedCount > 0 }, set: { if !$0 { failedCount = 0 } })) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("다시 골라 주세요.")
        }
    }

    /// number: VoiceOver가 어느 사진을 빼는지 말하게 몇 번째 사진인지 넘긴다.
    private func thumb(_ data: Data, number: Int, remove: @escaping () -> Void) -> some View {
        ZStack(alignment: .topTrailing) {
            PhotoThumb(data: data, size: 72)
            Button(action: remove) {
                AppIcon("xmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.6))
            }
            .buttonStyle(.borderless)
            .padding(2)
            .accessibilityLabel("\(number)번째 사진 빼기")
        }
    }
}

struct PhotoThumb: View {
    var data: Data
    var size: CGFloat
    var corner: CGFloat = 12

    var body: some View {
        Group {
            if let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Theme.inkTertiary.opacity(0.2)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// 사진을 긴 변 1600px JPEG로 줄인다. 위치(EXIF GPS) 정보는 다시 그리면서 빠진다 (11.2).
enum ImageShrinker {
    static func jpeg(from data: Data, maxSide: CGFloat = 1600) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height, 1))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.jpegData(compressionQuality: 0.8)
    }
}
