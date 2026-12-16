import SwiftUI
import StoreKit
import HockeyCore

/// 새 기록 저장 직후 화면: 저장됐다는 확인 → 이번 기록 요약 → 새 개인 기록 → 공유.
struct SessionSavedView: View {
    let session: Session
    let bests: [PersonalBest]
    let shotCount: Int
    var onClose: () -> Void

    @State private var shareImage: Image?
    @State private var popped = false
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    ZStack {
                        ConfettiBurst()
                        AppIcon("checkmark")
                            .font(.system(size: 30, weight: .black))
                            .foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                            .background(Theme.neonPink, in: Circle())
                            .overlay(Circle().stroke(Theme.achievementSoft, lineWidth: 6))
                            .scaleEffect(popped ? 1 : 0.3)
                            .rotationEffect(.degrees(popped ? 0 : -20))
                            .animation(.spring(response: 0.45, dampingFraction: 0.5), value: popped)
                    }
                    .frame(height: 110)
                    Text("저장했어요").font(.system(.title2, design: .rounded).bold()).foregroundStyle(Theme.title)
                    // 방금 탄 기록이면 챙겨 주는 한마디로 바꾼다(줄을 더하면 '닫기'가 첫 화면 밖으로 밀린다).
                    Text(CareNudge.afterIce(start: session.startsAt, end: session.endsAt, now: Date()) ?? "기록 탭과 성장 탭에서 바로 볼 수 있어요.")
                        .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    Sticker(text: "하키 +1", index: 0)
                        .rotationEffect(.degrees(-6))
                        .scaleEffect(popped ? 1 : 0.5).opacity(popped ? 1 : 0)
                        .animation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.25), value: popped)
                }
                .padding(.top, 12)
                .accessibilityElement(children: .combine)
                .onAppear {
                    popped = true
                    // 기록이 쌓인 사람에게만 별점을 부탁한다(규칙은 AppRating). 색종이 축하가 끝난 뒤에 띄운다.
                    if AppRater.noteSavedSession() {
                        Task { try? await Task.sleep(for: .seconds(1.5)); requestReview() }
                    }
                }

                SessionShareCard(session: session, bests: bests, shotCount: shotCount)
                    .frame(maxWidth: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 4)

                if !bests.isEmpty {
                    Card {
                        CardHeader(title: "신기록", systemImage: "rosette")
                        ForEach(bests, id: \.title) { b in
                            HStack {
                                Text(b.title).font(.subheadline.bold()).foregroundStyle(Theme.title)
                                Spacer()
                                Text("\(b.value)").font(.headline).foregroundStyle(Theme.neonPink)
                                Text("전엔 \(b.previous)").font(.caption).foregroundStyle(Theme.inkSecondary)
                            }
                            .frame(minHeight: 32)
                        }
                    }
                }

                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview("마하다 \(session.type.title) 기록", image: shareImage)) {
                        Label("이미지로 공유", icon: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: Theme.touch)
                    }
                    .buttonStyle(.bordered)
                }
                Button { onClose() } label: { Text("닫기") }
                    .buttonStyle(PinkButtonStyle())
                Text("공유 이미지에는 종류, 날짜, 시간, 기술 수, 골과 슛 수만 들어가요. 메모와 장소, 사진은 들어가지 않아요.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                // 연습 끝난 지금이 장비를 정리할 때다(날 닦기·말리기). 누르면 바로 저장된다.
                // '닫기' 아래에 둔다: 위에 두면 '닫기'가 첫 화면 밖으로 밀린다.
                GearCareCard(session: session)
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .task { shareImage = render() }
    }

    @MainActor
    private func render() -> Image? {
        let r = ImageRenderer(content: SessionShareCard(session: session, bests: bests, shotCount: shotCount)
            .frame(width: 360).environment(\.colorScheme, .light))
        r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) }
    }
}

/// 저장 순간의 색종이. 가운데서 퍼져 나가며 사라진다.
struct ConfettiBurst: View {
    @State private var fired = false
    private let count = 14

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                let angle = Double(i) / Double(count) * 2 * Double.pi
                let radius: CGFloat = i % 2 == 0 ? 82 : 60
                let colors = Theme.stickers + [Theme.neonPink, Theme.gold]
                RoundedRectangle(cornerRadius: 2)
                    .fill(colors[i % colors.count])
                    .frame(width: i % 3 == 0 ? 9 : 6, height: i % 3 == 0 ? 6 : 9)
                    .rotationEffect(.degrees(fired ? Double(i) * 47 : 0))
                    .offset(x: fired ? CGFloat(cos(angle)) * radius : 0, y: fired ? CGFloat(sin(angle)) * radius : 0)
                    .opacity(fired ? 0 : 1)
                    .animation(.easeOut(duration: 1.0).delay(0.15), value: fired)
            }
        }
        .onAppear { fired = true }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 기록 한 건 요약 카드(화면과 공유 이미지에 같이 쓴다). 색은 라이트·다크와 무관하게 고정.
struct SessionShareCard: View {
    let session: Session
    let bests: [PersonalBest]
    let shotCount: Int

    private var triedCount: Int { session.attempts.filter(\.tried).count }
    private var nickname: String { UserDefaults.standard.string(forKey: MyPrefs.nicknameKey) ?? "" }
    /// 배웠거나 써본 기술 이름(최대 3개).
    private var skillNames: [String] {
        let learned = session.learnings.compactMap { $0.skill?.name }
        let tried = session.attempts.filter(\.tried).compactMap { $0.skill?.name }
        return Array((session.type == .lesson ? learned : tried).prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(nickname.isEmpty ? "마하다" : "마하다 · \(nickname)").font(.system(.headline, design: .rounded).weight(.heavy))
                Spacer()
                Text(session.startsAt.formatted(.dateTime.month().day().weekday(.abbreviated))).font(.caption.bold())
            }
            .foregroundStyle(.white.opacity(0.9))
            HStack(spacing: 10) {
                AppIcon(session.type.systemImage).font(.title2)
                Text(session.type.title).font(.title.bold())
            }
            .foregroundStyle(.white)
            HStack(spacing: 8) {
                stat(minutesText(session.minutes), "탄 시간")
                if session.type == .lesson && !session.learnings.isEmpty {
                    stat("\(session.learnings.count)개", "배운 기술")
                } else if session.type.isGame && !session.attempts.isEmpty {
                    stat("\(triedCount)/\(session.attempts.count)", "써 본 기술")
                }
                if session.playedGoalie, let s = session.saves {
                    stat("\(s)", "세이브")
                } else if let g = session.goals {
                    stat("\(g)", "골")
                } else if shotCount > 0 {
                    stat("\(shotCount)", "슛")
                }
                if let m = session.moodAfter { moodStat(m) }
            }
            if !skillNames.isEmpty {
                Text(skillNames.joined(separator: " · ")).font(.footnote.bold()).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
            }
            if let b = bests.first {
                Label("신기록 · \(b.title) \(b.value)", icon: "rosette")
                    .font(.footnote.bold())
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Theme.neonPink, in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.heroGradient)
    }

    private func moodStat(_ m: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MoodFace(level: m, size: 22, label: Mood.label(m))
            Text("운동 후 기분").font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.headline).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
