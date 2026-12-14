import SwiftUI
import HockeyCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// AI 돌아보기를 기기 안 모델(Apple Intelligence)로 만든다. 다섯 칸(분석·느낀점·리액션·공감·기술적 피드백)을
/// 구조로 받아(guided generation) 한 칸도 빠지지 않게 한다. 빈 칸이 오면 한 번 더 묻고, 그래도 비면 실패로 본다.
/// 성장 탭 'AI 돌아보기'와 내가 쓴 주간·월간 돌아보기의 AI 답이 같이 쓴다.
enum AIReflector {
    enum Failure: Error {
        case unavailable(String)
        case failed
    }

    static func reflect(_ input: String) async throws -> SummaryFacts.Reflection {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                for _ in 0..<2 {
                    let session = LanguageModelSession(instructions: SummaryFacts.instructions)
                    guard let out = try? await session.respond(to: "사실:\n\(input)", generating: AIReflection.self).content else { continue }
                    let r = SummaryFacts.Reflection(analysis: out.analysis, feeling: out.feeling, reaction: out.reaction,
                                                    empathy: out.empathy, technical: out.technical)
                    if r.isComplete { return r }
                }
                throw Failure.failed
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: throw Failure.unavailable("이 아이폰은 Apple Intelligence를 지원하지 않아서 AI 돌아보기를 쓸 수 없어요.")
                case .appleIntelligenceNotEnabled: throw Failure.unavailable("설정 → Apple Intelligence 및 Siri에서 Apple Intelligence를 켜 주세요.")
                case .modelNotReady: throw Failure.unavailable("AI 모델을 준비하는 중이에요. 잠시 뒤 다시 해 주세요.")
                @unknown default: throw Failure.unavailable("지금은 AI 돌아보기를 쓸 수 없어요.")
                }
            }
        }
        #endif
        throw Failure.unavailable("AI 돌아보기는 iOS 26 이상에서 Apple Intelligence를 지원하는 아이폰에서만 쓸 수 있어요.")
    }

    /// 이 아이폰이 Apple Intelligence를 지원하는가(iOS 26 이상, 지원 기기). 아직 안 켰거나 모델을 받는 중이어도 지원 기기면 참.
    /// 지원하지 않는 기기에는 AI 돌아보기를 아예 보이지 않는다(개인정보처리방침 5항).
    static var deviceSupported: Bool {
        if isDemo { return true }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .unavailable(.deviceNotEligible) = SystemLanguageModel.default.availability { return false }
            return true
        }
        #endif
        return false
    }

    /// 화면 점검용 실행 옵션(시뮬레이터엔 Apple Intelligence가 없다).
    static var isDemo: Bool {
        let a = ProcessInfo.processInfo.arguments
        return a.contains("-demoAIReflection") || a.contains("-demoAIThinking")
    }

    /// 화면에 보일 오류 문장.
    static func message(_ error: Error) -> String {
        if case Failure.unavailable(let m) = error { return m }
        return "AI 돌아보기를 만들지 못했어요. 잠시 뒤 다시 해 주세요."
    }

    /// 화면 점검용(-demoAIReflection): 시뮬레이터엔 Apple Intelligence가 없어 다섯 칸 모습을 볼 수 없다.
    static var demo: SummaryFacts.Reflection? {
        guard ProcessInfo.processInfo.arguments.contains("-demoAIReflection") else { return nil }
        return .init(analysis: "이번 주엔 수업 2번, 미니게임 1번으로 3시간 탔어요. 크로스오버를 두 번 써 봤어요.",
                     feeling: "주 세 번을 빠지지 않고 탄 게 눈에 띄어요. 흐름이 잡혀 가고 있어요.",
                     reaction: "미니게임에서 크로스오버를 써 봤네요, 멋져요!",
                     empathy: "새 기술을 몸에 익히는 건 시간이 걸리죠. 그래도 꾸준히 돌아보는 마음이 좋아요.",
                     technical: "다음엔 하키 스톱을 연습해 보세요. 콘 두 개 사이를 오가며 양쪽 방향으로 다섯 번씩 멈춰 보세요.")
    }
}

extension Session {
    /// AI에 넘길 이 기록의 사실(하키 기록만. 일기·건강은 없다).
    var summaryFact: SummaryFacts.SessionFact {
        SummaryFacts.SessionFact(
            at: startsAt, type: type, minutes: minutes,
            learned: learnings.compactMap { $0.skill?.name },
            tried: attempts.filter(\.tried).compactMap { a in a.skill.map { (skill: $0.name, outcome: a.outcome) } },
            untried: attempts.filter { !$0.tried }.compactMap { $0.skill?.name },
            notes: [learnedToday, wentWell, coachNotes, review, nextGoal].filter { !$0.isEmpty }.joined(separator: " "))
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct AIReflection {
    @Guide(description: "분석: 이 기간 활동 횟수, 시간, 종류, 배우고 써 본 기술을 사실 그대로 1~2문장")
    var analysis: String
    @Guide(description: "느낀점: 기록을 보고 받은 인상 1~2문장")
    var feeling: String
    @Guide(description: "리액션: 잘한 순간 하나에 반갑게 반응하는 1~2문장")
    var reaction: String
    @Guide(description: "공감: 힘들었을 점이나 글에 드러난 마음에 공감하는 1~2문장")
    var empathy: String
    @Guide(description: "기술적 피드백: 다음에 연습할 기술 하나와 구체적인 연습 방법 1~2문장")
    var technical: String
}
#endif

/// 다섯 칸을 제목과 함께 보여 준다.
struct ReflectionSections: View {
    let reflection: SummaryFacts.Reflection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(reflection.sections, id: \.title) { s in
                VStack(alignment: .leading, spacing: 4) {
                    Label { Text(s.title) } icon: { AppIcon(icon(s.title)) }
                        .font(.subheadline.bold()).foregroundStyle(color(s.title))
                    Text(s.text).font(.body).foregroundStyle(Theme.title)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("reflection-\(s.title)")
            }
        }
        .padding(.vertical, 4)
    }

    private func icon(_ t: String) -> String {
        switch t {
        case "분석": return "chart.bar.fill"
        case "느낀점": return "lightbulb.fill"
        case "리액션": return "hands.clap.fill"
        case "공감": return "heart.fill"
        default: return "figure.hockey"
        }
    }

    private func color(_ t: String) -> Color {
        switch t {
        case "분석": return Theme.accent
        case "느낀점": return Theme.mintText
        case "리액션": return Theme.neonPink
        case "공감": return Theme.warning
        default: return Theme.accentText
        }
    }
}
