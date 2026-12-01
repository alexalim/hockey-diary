import Foundation

/// 앱 검색 창 공통 규칙. 띄어쓰기·대소문자를 무시하고, 이름 칸은 한글 초성만 쳐도 찾는다("ㅋㄹㅅ" → 크로스오버).
/// 기술 고르기·드릴 찾기·기술 도감·링크장·기록 검색이 같이 쓴다.
/// - 치는 도중 글자('크로스오'를 치다 생기는 '크로스ㅇ')도 맞는다. 홀로 선 자음은 그 자음으로 시작하는 글자와 맞는다.
/// - 기술 사전의 기술은 영어 이름으로도 찾는다(SkillGuide.english).
public enum SkillSearch {
    /// names: 이름처럼 짧은 칸(초성·영어 이름 허용). texts: 설명·본문처럼 긴 칸(글자 그대로만).
    public static func matches(_ query: String, names: [String], texts: [String] = []) -> Bool {
        let q = normalized(query)
        guard !q.isEmpty else { return true }
        for n in names {
            if fuzzyContains(normalized(n), q) { return true }
            if english(n).contains(where: { $0.contains(q) }) { return true }
        }
        return texts.contains { normalized($0).contains(q) }
    }

    private static let initials: [Character] = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")

    /// 이름이나 분류가 검색어에 맞는가. 빈 검색어는 모두 맞다.
    public static func matches(_ query: String, name: String, category: String = "") -> Bool {
        matches(query, names: [name, category])
    }

    /// 이름이 검색어에 얼마나 잘 맞는가. 작을수록 위. 이름에 안 맞으면 nil.
    /// 0 같음 · 1 이름이 검색어로 시작 · 2 단어 하나가 검색어로 시작("하키 스톱"의 '스톱') · 3 이름 중간에 들어 있음.
    /// 초성 검색도 같은 단계로 센다(초성은 이름에만, 분류에는 쓰지 않는다: 'ㅅㅌ'가 분류 '슈팅'에 걸려 슈팅 기술이 다 나왔다).
    /// 영어 이름으로 맞으면 한글로 맞은 것과 같은 단계로 센다.
    public static func rank(_ query: String, name: String) -> Int? {
        let q = normalized(query)
        guard !q.isEmpty else { return 0 }
        let full = normalized(name)
        let words = name.split(whereSeparator: { $0.isWhitespace }).map { normalized(String($0)) }
        var best: Int?
        func consider(_ r: Int) { best = min(best ?? r, r) }
        if fuzzyEquals(full, q) { consider(0) }
        else if fuzzyHasPrefix(full, q) { consider(1) }
        else if words.contains(where: { fuzzyHasPrefix($0, q) }) { consider(2) }
        else if fuzzyContains(full, q) { consider(3) }
        for e in english(name) {
            if e == q { consider(0) } else if e.hasPrefix(q) { consider(1) } else if e.contains(q) { consider(3) }
        }
        return best
    }

    /// 초성만 친 검색어인가("ㅋㄹㅅ").
    public static func isInitialsOnly(_ query: String) -> Bool {
        let q = normalized(query)
        return !q.isEmpty && q.allSatisfy { initials.contains($0) }
    }

    /// 아직 글자를 치는 중인가: 마지막이 홀로 선 자음('크로스ㅇ', 'ㅋㄹ').
    /// 이건 찾는 중이지 새 기술 이름이 아니다(새 기술 추가 버튼을 띄우지 않는다).
    public static func isStillTyping(_ query: String) -> Bool {
        guard let last = normalized(query).last else { return false }
        return initials.contains(last)
    }

    /// 검색어와 이름이 사실상 같은가(새 기술 추가 버튼을 숨길지 판단). 영어 이름도 같은 기술로 본다.
    public static func isSame(_ query: String, _ name: String) -> Bool {
        let q = normalized(query)
        return q == normalized(name) || english(name).contains(q)
    }

    static func normalized(_ s: String) -> String {
        String(s.lowercased().filter { !$0.isWhitespace })
    }

    /// 사전 기술의 영어 이름(정규화). 사전에 없으면 빈 배열.
    static func english(_ name: String) -> [String] {
        (SkillGuide.english[name.trimmingCharacters(in: .whitespacesAndNewlines)] ?? []).map(normalized)
    }

    /// 한글 음절은 초성으로, 나머지는 그대로.
    static func initialsOf(_ s: String) -> String {
        String(s.map { ch -> Character in initialOf(ch) ?? ch })
    }

    private static func initialOf(_ ch: Character) -> Character? {
        guard let v = ch.unicodeScalars.first?.value, ch.unicodeScalars.count == 1, (0xAC00...0xD7A3).contains(v) else { return nil }
        return initials[Int((v - 0xAC00) / 588)]
    }

    /// 검색어 한 글자가 이름 한 글자에 맞는가. 홀로 선 자음은 그 자음으로 시작하는 음절에도 맞는다.
    /// 초성 비교는 검색어가 전부 초성일 때('ㅋㄹㅅ')나 맨 끝 글자(치는 중인 '크로스ㅇ')만.
    /// 앞쪽에 섞인 초성('ㅋ로')은 치는 중이 아니라서 글자 그대로 본다.
    private static func charMatches(_ t: Character, _ q: Character, initialOK: Bool) -> Bool {
        t == q || (initialOK && initials.contains(q) && initialOf(t) == q)
    }

    /// 검색어 i번째 글자에 초성 비교를 허용하는가.
    private static func initialAllowed(_ qa: [Character]) -> (Int) -> Bool {
        let all = qa.allSatisfy { initials.contains($0) }
        return { i in all || i == qa.count - 1 }
    }

    private static func fuzzyHasPrefix(_ t: String, _ q: String) -> Bool {
        let ta = Array(t), qa = Array(q)
        guard qa.count <= ta.count else { return false }
        let ok = initialAllowed(qa)
        return qa.indices.allSatisfy { charMatches(ta[$0], qa[$0], initialOK: ok($0)) }
    }

    private static func fuzzyEquals(_ t: String, _ q: String) -> Bool {
        t.count == q.count && fuzzyHasPrefix(t, q)
    }

    private static func fuzzyContains(_ t: String, _ q: String) -> Bool {
        let ta = Array(t), qa = Array(q)
        guard qa.count <= ta.count else { return false }
        let ok = initialAllowed(qa)
        for i in 0...(ta.count - qa.count) where qa.indices.allSatisfy({ charMatches(ta[i + $0], qa[$0], initialOK: ok($0)) }) {
            return true
        }
        return false
    }
}
