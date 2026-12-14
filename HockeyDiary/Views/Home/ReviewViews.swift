import SwiftUI
import SwiftData
import HockeyCore

/// 홈: 끝난 주·달을 돌아보자는 카드. 그 기간에 기록이 있고 아직 안 돌아봤을 때만 보인다(PeriodReviewRule).
struct PeriodReviewPromptCard: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    @Query private var reviews: [PeriodReview]
    @State private var writing: PeriodReviewRule.Due?
    /// 간단 홈 요약판에선 한 줄 배너로(카드가 한 화면을 넘겼다, 12-08). 쓰기·건너뛰기는 같다.
    var compact = false
    /// 한 줄 배너 밑에 '알림 N개 더'로 보일 다른 알림 수.
    var more = 0

    private var due: PeriodReviewRule.Due? {
        PeriodReviewRule.due(now: Date(), sessionDates: sessions.map(\.startsAt),
                             reviewed: reviews.map { (kind: $0.kind, start: $0.start) })
    }

    var body: some View {
        if let due, compact {
            let facts = ReviewFacts(due: due, sessions: sessions)
            HStack(spacing: 8) {
                Button { writing = due } label: {
                    HStack(spacing: 8) {
                        AppIcon("arrow.counterclockwise.circle").foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(PeriodReviewRule.title(due)) 돌아보기").font(.subheadline.bold()).foregroundStyle(Theme.title).lineLimit(1)
                            Text(more > 0 ? "\(facts.line) · 알림 \(more)개 더" : facts.line).font(.caption2).foregroundStyle(Theme.inkSecondary)
                        }
                        Spacer(minLength: 0)
                        AppIcon("chevron.right").font(.caption).foregroundStyle(Theme.inkSecondary)
                    }
                    .frame(minHeight: Theme.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button("건너뛰기") {
                    context.insert(PeriodReview(due: due, text: "", skipped: true))
                    context.saveOrReport()
                }
                .font(.footnote.weight(.semibold)).buttonStyle(.bordered)
            }
            .padding(.horizontal, 14).padding(.vertical, 4)
            .background(Theme.mintSoft, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("review-prompt")
            .sheet(item: $writing) { d in NavigationStack { PeriodReviewWriteView(due: d) } }
        } else if let due {
            let facts = ReviewFacts(due: due, sessions: sessions)
            Card(tint: Theme.mintSoft) {
                CardHeader(title: "\(PeriodReviewRule.title(due)) 돌아보기", systemImage: "arrow.counterclockwise.circle")
                Text(facts.line).font(.subheadline.bold()).foregroundStyle(Theme.title)
                if !facts.wentWell.isEmpty {
                    Text("잘한 것: " + facts.wentWell.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.inkSecondary).lineLimit(2)
                }
                Button { writing = due } label: {
                    Text("돌아보기 한 줄 쓰기").frame(maxWidth: .infinity, minHeight: Theme.touch)
                }
                .buttonStyle(CobaltButtonStyle())
                Button("이번엔 돌아보기 건너뛰기") {
                    context.insert(PeriodReview(due: due, text: "", skipped: true))
                    context.saveOrReport()
                }
                .font(.footnote).buttonStyle(.borderless).foregroundStyle(Theme.inkSecondary)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("review-prompt")
            .sheet(item: $writing) { d in NavigationStack { PeriodReviewWriteView(due: d) } }
        }
    }
}

extension PeriodReviewRule.Due: Identifiable { public var id: String { "\(kind.rawValue)-\(start.timeIntervalSince1970)" } }

/// 돌아보기에 보여 줄 그 기간 숫자.
struct ReviewFacts {
    let count: Int
    let minutes: Int
    let wentWell: [String]

    init(due: PeriodReviewRule.Due, sessions: [Session]) {
        let mine = sessions.filter { $0.startsAt >= due.start && $0.startsAt < due.end }
        count = mine.count
        minutes = mine.reduce(0) { $0 + $1.minutes }
        wentWell = Array(mine.map(\.wentWell).filter { !$0.isEmpty }.prefix(3))
    }

    var line: String { "기록 \(count)번 · \(minutesText(minutes))" }
}

/// 돌아보기 쓰기: 그 기간 숫자와 잘한 것을 보고 한 줄. 월간이면 영상 남기기를 권한다.
struct PeriodReviewWriteView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    let due: PeriodReviewRule.Due
    @State private var text = ""

    var body: some View {
        let facts = ReviewFacts(due: due, sessions: sessions)
        Form {
            Section {
                Text(facts.line)
                ForEach(facts.wentWell, id: \.self) { Text("잘한 것 · \($0)").font(.subheadline) }
            } header: {
                Text(PeriodReviewRule.title(due))
            }
            Section {
                TextField(due.kind == .month ? "이번 달 가장 늘었다고 느낀 것, 다음 달에 할 것" : "이번 주 가장 좋았던 것, 다음 주에 할 것",
                          text: $text, axis: .vertical)
                    .lineLimit(3...8)
            } header: {
                Text("돌아보기 한 줄")
            } footer: {
                if due.kind == .month {
                    Text("한 달에 한 번 타는 모습을 짧게 찍어 두면, 석 달 뒤 영상과 비교해 볼 수 있어요.")
                }
            }
        }
        .navigationTitle("\(due.kind == .month ? "월간" : "주간") 돌아보기")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("저장") {
                    context.insert(PeriodReview(due: due, text: text.trimmingCharacters(in: .whitespacesAndNewlines), skipped: false))
                    context.saveOrReport()
                    dismiss()
                }
                .fontWeight(.semibold)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

/// 성장 탭: 지난 돌아보기 모음(최근 5개). 쓴 게 없으면 안 보인다.
struct PastReviewsCard: View {
    @Query(sort: \PeriodReview.start, order: .reverse) private var reviews: [PeriodReview]

    var body: some View {
        let written = Array(reviews.filter { !$0.skipped && !$0.text.isEmpty }.prefix(5))
        if !written.isEmpty {
            Card {
                CardHeader(title: "지난 돌아보기", systemImage: "text.book.closed")
                // 누르면 내 글과 AI 답을 본다. 글만 있는 카드라 눌러도 아무 반응이 없었다(빌드 154 제보).
                ForEach(written) { r in
                    NavigationLink { PastReviewDetailView(review: r) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Self.title(r)).font(.caption.bold()).foregroundStyle(Theme.inkSecondary)
                                Text(r.text).font(.subheadline).foregroundStyle(Theme.title).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 8)
                            AppIcon("chevron.right").font(.caption.bold()).foregroundStyle(Theme.inkTertiary)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("past-review")
                }
            }
        }
    }

    static func title(_ r: PeriodReview) -> String {
        PeriodReviewRule.title(r.due).replacingOccurrences(of: "지난주", with: "주간")
    }
}

/// 지난 돌아보기 하나: 그 기간 숫자, 내가 쓴 글, AI 답(분석·느낀점·리액션·공감·기술적 피드백).
/// AI 답은 AI 돌아보기를 켠 지원 기기에서만, 처음 열 때 기기 안 모델로 만들어 남긴다(다시 열면 그대로). 다시 받기도 할 수 있다.
struct PastReviewDetailView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Session.startsAt, order: .reverse) private var sessions: [Session]
    @AppStorage("aiSummaryIncludeNotes") private var includeNotes = true
    @AppStorage("aiSummaryEnabled") private var aiEnabled = false
    let review: PeriodReview
    @State private var working = false
    @State private var errorText: String?

    var body: some View {
        let facts = ReviewFacts(due: review.due, sessions: sessions)
        List {
            Section {
                Text(facts.line).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                Text(review.text).font(.body).foregroundStyle(Theme.title)
            } header: {
                Text(PastReviewsCard.title(review))
            }
            if !aiOn {
                // AI를 켠 사람만(개인정보처리방침 5항). 지원 기기에서만 켜는 곳을 알려 준다.
                if AIReflector.deviceSupported {
                    Section {
                        Text("성장 → AI로 돌아보기에서 켜면 이 글에 AI 답을 받을 수 있어요.")
                            .font(.footnote).foregroundStyle(Theme.inkSecondary)
                    }
                }
            } else if working {
                Section { AIThinkingView() }
                    .listRowBackground(AIGlowBackground())
            } else if let reply = review.aiReply {
                Section {
                    ReflectionSections(reflection: reply)
                } header: {
                    Label { Text("AI 답") } icon: { AppIcon("sparkles") }
                } footer: {
                    Text("아이폰 안의 Apple Intelligence가 이 글과 그 기간 하키 기록만 읽고 썼어요. 틀릴 수 있어요.")
                }
                Section { Button("AI 답 다시 받기") { run() } }
            } else {
                Section {
                    Button { run() } label: {
                        Label("AI 답 받기", icon: "sparkles").frame(maxWidth: .infinity, minHeight: Theme.touch)
                    }
                    .accessibilityIdentifier("review-ai-reply")
                } footer: {
                    Text("분석·느낀점·리액션·공감·기술적 피드백으로 답해요. 이 글과 그 기간 하키 기록만 아이폰 안에서 읽고, 어디에도 안 보내요.")
                }
            }
            if let errorText { Section { Text(errorText).foregroundStyle(Theme.danger) } }
        }
        .navigationTitle("\(review.kind == .month ? "월간" : "주간") 돌아보기")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let d = AIReflector.demo {
                aiEnabled = true
                if review.aiReply == nil { review.aiReply = d }
            }
            // AI를 켰으면 처음 열 때 바로 답을 만든다(기기 안에서만). 만든 답은 남겨 두어 다시 열 때는 그대로 보인다.
            if aiOn && review.aiReply == nil && !working && errorText == nil { run() }
        }
    }

    /// AI 돌아보기를 켰고 이 아이폰이 지원할 때만 AI 답을 보이고 만든다.
    private var aiOn: Bool { aiEnabled && AIReflector.deviceSupported }

    private func run() {
        let mine = sessions.filter { $0.startsAt >= review.start && $0.startsAt < review.end }.map(\.summaryFact)
        let input = SummaryFacts.text(periodTitle: PastReviewsCard.title(review), sessions: mine,
                                      includeNotes: includeNotes, userReview: review.text)
        working = true
        errorText = nil
        Task {
            defer { working = false }
            do {
                let r = try await AIReflector.reflect(input)
                withAnimation(.easeOut(duration: 0.35)) { review.aiReply = r }
                context.saveOrReport()
            } catch {
                errorText = AIReflector.message(error)
            }
        }
    }
}
