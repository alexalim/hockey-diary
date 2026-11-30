import SwiftUI
import SwiftData
import HockeyCore

/// 시즌 리포트 (P1). 하키 숫자와 기술 이름만 담은 이미지를 만들어 저장·공유한다.
/// 일기·건강·사진·위치는 리포트 타입에 칸이 없어 들어갈 수 없다 (T09).
struct SeasonReportView: View {
    @Query(sort: \Session.startsAt) private var sessions: [Session]
    @Query private var learnings: [SkillLearning]
    @Query private var attempts: [SkillAttempt]
    @Query private var journals: [DailyJournal]
    @Environment(\.displayScale) private var displayScale

    enum Range: String, CaseIterable { case season, year, quarter, all
        var title: String {
            switch self { case .season: return "이번 시즌"; case .year: return "올해"; case .quarter: return "최근 90일"; case .all: return "전체" }
        }
    }
    @State private var range: Range = .season

    private var bounds: (Date?, Date) {
        let cal = Calendar.current, now = Date()
        switch range {
        case .season:
            // 9월에 시작하는 시즌(9월~이듬해 8월)으로 본다.
            let y = cal.component(.year, from: now), m = cal.component(.month, from: now)
            let start = cal.date(from: DateComponents(year: m >= 9 ? y : y - 1, month: 9, day: 1))
            return (start, now)
        case .year: return (cal.date(from: DateComponents(year: cal.component(.year, from: now), month: 1, day: 1)), now)
        case .quarter: return (Period.quarter.start(from: now), now)
        case .all: return (nil, now)
        }
    }

    private var report: SeasonReport {
        let (from, to) = bounds
        let events = learnings.compactMap { l -> SeasonReport.SkillEvent? in
            guard let n = l.skill?.name, let at = l.session?.startsAt else { return nil }
            return .init(skill: n, at: at, lesson: true, tried: false)
        } + attempts.compactMap { a -> SeasonReport.SkillEvent? in
            guard let n = a.skill?.name, let at = a.session?.startsAt else { return nil }
            return .init(skill: n, at: at, lesson: false, tried: a.tried)
        }
        // '리포트 공유'를 켠 일기만 넘긴다.
        let shared = journals.filter { !$0.isPrivate }.map { SeasonReport.SharedLine(at: $0.entryDate, text: $0.body) }
        return SeasonReport.make(title: range.title, from: from, to: to, samples: sessions.map(\.sample),
                                 skillEvents: events, sharedLines: shared)
    }

    var body: some View {
        let r = report
        ScrollView {
            VStack(spacing: 16) {
                Picker("기간", selection: $range) {
                    ForEach(Range.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                ReportCard(report: r)
                    .frame(width: 330, height: 412)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                if r.sessions == 0 {
                    EmptyHint(text: "이 기간엔 활동 기록이 없어요. 활동을 남기면 리포트가 채워져요.")
                } else if let image = render(r) {
                    ShareLink(item: image, preview: SharePreview("마하다 \(r.title) 리포트", image: image)) {
                        Label("이미지 저장·공유", icon: "square.and.arrow.up")
                    }
                    .buttonStyle(PinkButtonStyle())
                }
                Text("리포트에는 횟수, 시간, 기술 이름이 들어가요. 일기는 '시즌 리포트에 이 일기 싣기'를 켠 것만 한 줄 들어가요. 메모, 수면, 심박, 사진, 위치는 안 넣어요.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("시즌 리포트")
        .navigationBarTitleDisplayMode(.inline)
    }

    @MainActor
    private func render(_ r: SeasonReport) -> Image? {
        let renderer = ImageRenderer(content: ReportCard(report: r).frame(width: 360, height: 450).environment(\.colorScheme, .light))
        renderer.scale = 3
        guard let ui = renderer.uiImage else { return nil }
        return Image(uiImage: ui)
    }
}

/// 리포트 카드 그림(화면과 이미지에 같이 쓴다). 색은 라이트·다크와 무관하게 고정.
struct ReportCard: View {
    let report: SeasonReport

    var body: some View {
        ZStack {
            Theme.heroGradient
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("마하다").font(.system(.headline, design: .rounded).weight(.heavy))
                    Spacer()
                    Text(report.title).font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Theme.neonPink, in: Capsule())
                }
                Text(rangeText).font(.caption).opacity(0.8)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(report.sessions)").font(.system(size: 46, weight: .black, design: .rounded))
                    Text("번 탔어요").font(.headline)
                }
                Text("총 \(minutesText(report.minutes))").font(.title3.bold())
                HStack(spacing: 8) {
                    stat("수업", report.byType[.lesson] ?? 0)
                    stat("경기", (report.byType[.miniGame] ?? 0) + (report.byType[.regularGame] ?? 0))
                    stat("자유 연습", report.byType[.freePractice] ?? 0)
                }
                if !report.topSkills.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("많이 한 기술").font(.caption.bold()).opacity(0.8)
                        ForEach(Array(report.topSkills.prefix(report.sharedLines.isEmpty ? 3 : 2)), id: \.name) { s in
                            Text("· \(s.name)  수업 \(s.lessons) · 경기에서 써 봄 \(s.tried)").font(.subheadline)
                        }
                    }
                }
                if !report.sharedLines.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("한 줄 일기").font(.caption.bold()).opacity(0.8)
                        ForEach(report.sharedLines, id: \.self) { line in
                            Text("“\(line)”").font(.subheadline).lineLimit(2)
                        }
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    if (report.bySurface[.pond] ?? 0) > 0 { Label("폰드 \(report.bySurface[.pond]!)번", icon: "water.waves").font(.caption) }
                    if report.bestDays > 0 { Label("기분 최고였던 날 \(report.bestDays)일", icon: "heart.fill").font(.caption) }
                    Spacer()
                    AppIcon("hockey.puck.fill").opacity(0.6)
                }
            }
            .foregroundStyle(.white)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var rangeText: String {
        let f = Date.FormatStyle(date: .abbreviated, time: .omitted)
        return report.from.map { "\($0.formatted(f)) ~ \(report.to.formatted(f))" } ?? "처음부터 \(report.to.formatted(f))까지"
    }

    private func stat(_ title: String, _ n: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(.title2.bold())
            Text(title).font(.caption).opacity(0.85)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
