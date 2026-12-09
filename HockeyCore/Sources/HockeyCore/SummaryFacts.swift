import Foundation

/// AI 요약에 넘길 사실 목록. 사용자가 고른 기간의 하키 기록만 담는다.
/// 하루 일기·기분 메모·건강(수면·심박·생리)은 입력 타입에 없어서 넘길 수 없다 (11.2).
public enum SummaryFacts {
    public struct SessionFact: Sendable {
        public let at: Date
        public let type: ActivityType
        public let minutes: Int
        public let learned: [String]
        public let tried: [(skill: String, outcome: AttemptOutcome?)]
        public let untried: [String]
        public let notes: String

        public init(at: Date, type: ActivityType, minutes: Int, learned: [String],
                    tried: [(skill: String, outcome: AttemptOutcome?)], untried: [String], notes: String) {
            self.at = at; self.type = type; self.minutes = minutes; self.learned = learned
            self.tried = tried; self.untried = untried; self.notes = notes
        }
    }

    /// 모델 입력 길이를 줄이려고 최근 maxSessions개, 메모는 각 120자까지.
    public static func text(periodTitle: String, sessions: [SessionFact], includeNotes: Bool, maxSessions: Int = 20) -> String {
        let recent = sessions.sorted { $0.at > $1.at }.prefix(maxSessions).sorted { $0.at < $1.at }
        let f = Date.FormatStyle(date: .abbreviated, time: .omitted)
        var lines = ["기간: \(periodTitle)", "활동 \(sessions.count)회, 총 \(sessions.reduce(0) { $0 + $1.minutes })분"]
        for s in recent {
            var parts = ["\(s.at.formatted(f)) \(s.type.title) \(s.minutes)분"]
            if !s.learned.isEmpty { parts.append("배운 기술: \(s.learned.joined(separator: ", "))") }
            if !s.tried.isEmpty {
                parts.append("써본 기술: " + s.tried.map { "\($0.skill)(\($0.outcome?.title ?? "결과 미입력"))" }.joined(separator: ", "))
            }
            if !s.untried.isEmpty { parts.append("기회가 없어 못 써본 기술: \(s.untried.joined(separator: ", "))") }
            let note = s.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if includeNotes && !note.isEmpty { parts.append("메모: \(String(note.prefix(120)))") }
            lines.append("- " + parts.joined(separator: " / "))
        }
        return lines.joined(separator: "\n")
    }

    /// 사용자가 쓴 돌아보기 글을 사실 앞에 붙인다(내가 쓴 돌아보기에 AI가 답할 때).
    public static func text(periodTitle: String, sessions: [SessionFact], includeNotes: Bool, userReview: String) -> String {
        let mine = userReview.trimmingCharacters(in: .whitespacesAndNewlines)
        let facts = text(periodTitle: periodTitle, sessions: sessions, includeNotes: includeNotes)
        return mine.isEmpty ? facts : "내가 쓴 돌아보기: \(String(mine.prefix(300)))\n\(facts)"
    }

    /// AI 돌아보기의 다섯 칸. 하나라도 비면 보여 주지 않는다(필수).
    public struct Reflection: Codable, Equatable, Sendable {
        public var analysis: String
        public var feeling: String
        public var reaction: String
        public var empathy: String
        public var technical: String

        public init(analysis: String, feeling: String, reaction: String, empathy: String, technical: String) {
            self.analysis = analysis; self.feeling = feeling; self.reaction = reaction
            self.empathy = empathy; self.technical = technical
        }

        public struct Part: Equatable, Sendable {
            public let title: String
            public let text: String
        }

        /// 화면에 보일 순서와 제목. 기호는 걷어 낸다.
        public var sections: [Part] {
            [("분석", analysis), ("느낀점", feeling), ("리액션", reaction), ("공감", empathy), ("기술적 피드백", technical)]
                .map { Part(title: $0.0, text: SummaryFacts.clean($0.1)) }
        }

        /// 비어 있는 칸의 제목.
        public var missing: [String] { sections.filter { $0.text.isEmpty }.map(\.title) }
        public var isComplete: Bool { missing.isEmpty }
    }

    /// 모델 지시문. 사실만, 친구에게 말하듯 부드러운 해요체, 기호 없이, 인과·예측·의료 조언 금지.
    /// 다섯 칸(분석·느낀점·리액션·공감·기술적 피드백)을 모두 채운다.
    public static let instructions = """
    너는 아이스하키 다이어리 앱 '마하다'의 회고 도우미다. 아래 사실만 근거로 돌아본다.
    다섯 칸을 모두 채운다. 칸마다 1~2문장이다.
    분석: 이 기간 활동 횟수, 시간, 종류, 배우고 써 본 기술을 사실 그대로 정리한다.
    느낀점: 기록을 보고 네가 받은 인상을 말한다. 꾸준함이나 흐름처럼 기록에서 보이는 것만.
    리액션: 잘한 순간 하나에 반갑게 반응한다. 예: "크로스오버를 경기에서 써 봤네요, 멋져요!"
    공감: 힘들었을 점이나 메모·돌아보기 글에 드러난 마음에 공감한다. 못 써 본 기술은 실패가 아니라 기회가 없었던 것으로 다룬다.
    기술적 피드백: 다음에 연습해 볼 기술 하나와 연습 방법 하나를 구체적으로 알려 준다.
    '내가 쓴 돌아보기'가 있으면 그 글에 답하듯 느낀점·리액션·공감에서 그 내용을 짚는다.
    친구에게 말하듯 부드러운 해요체로 쓴다. 문장 끝은 "~했어요", "~예요", "~해 보세요"처럼 쓰고, "~했다", "~이다", "~합니다"는 쓰지 않는다.
    별표(**), 샵(#), 하이픈 목록 같은 기호는 쓰지 않는다. 숫자는 사실에 있는 것만 쓴다.
    원인을 단정하지 말고, 경기력을 예측하거나 몸 상태·의료 조언을 하지 않는다.
    """

    /// 모델이 기호를 섞어 내도 화면에는 깨끗한 문장만 보이게 한다.
    public static func clean(_ text: String) -> String {
        var t = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
        t = t.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            var l = line.trimmingCharacters(in: .whitespaces)
            while l.hasPrefix("#") { l.removeFirst() }
            if l.hasPrefix("- ") || l.hasPrefix("* ") || l.hasPrefix("• ") { l.removeFirst(2) }
            return l.trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
