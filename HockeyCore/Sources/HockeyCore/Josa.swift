import Foundation

/// 받침에 따라 조사를 고른다. 한글이 아닌 글자로 끝나면 받침 없는 쪽을 쓴다.
public enum Josa {
    /// "A세트로", "블랙스틸로", "1번으로". ㄹ 받침은 '로'.
    public static func ro(_ word: String) -> String {
        guard let last = word.unicodeScalars.last else { return word + "로" }
        let v = last.value
        if (0xAC00...0xD7A3).contains(v) {
            let jong = (v - 0xAC00) % 28
            return word + ((jong == 0 || jong == 8) ? "로" : "으로")
        }
        // 숫자로 끝나면 읽는 소리 기준: 0,1,3,6,7,8은 받침 있음(영, 일, 삼, 육, 칠, 팔). 1·7·8은 ㄹ이라 '로'.
        if let d = Int(String(last)), (0...9).contains(d) {
            return word + ([0, 3, 6].contains(d) ? "으로" : "로")
        }
        return word + "로"
    }
    /// "수업을"/"스톱을"/"링크를". 끼워 넣는 이름 뒤 조사를 받침에 맞춘다.
    public static func eul(_ word: String) -> String { pick(word, "을", "를") }
    /// "스톱이"/"링크가"
    public static func ga(_ word: String) -> String { pick(word, "이", "가") }
    /// "수업이랑"/"자유 연습이랑"/"링크랑"
    public static func rang(_ word: String) -> String { pick(word, "이랑", "랑") }
    /// "초급은"/"고수는"
    public static func eun(_ word: String) -> String { pick(word, "은", "는") }
    /// "7일과"/"전체와"
    public static func gwa(_ word: String) -> String { pick(word, "과", "와") }

    /// 받침 있으면 앞, 없으면 뒤. 한글이 아니면 숫자는 읽는 소리 기준, 그 밖은 받침 없는 쪽.
    static func pick(_ word: String, _ with: String, _ without: String) -> String {
        guard let last = word.unicodeScalars.last else { return word + without }
        let v = last.value
        if (0xAC00...0xD7A3).contains(v) { return word + ((v - 0xAC00) % 28 == 0 ? without : with) }
        if let d = Int(String(last)), (0...9).contains(d) { return word + ([0, 1, 3, 6, 7, 8].contains(d) ? with : without) }
        return word + without
    }
}
