import AVFoundation

/// 연습 중 횟수·남은 시간을 소리로 알려준다. 장갑 끼고 화면을 안 봐도 되게.
/// 다른 앱 음악은 잠깐 줄였다가 돌려놓는다. 기기 안 음성 합성만 쓴다(네트워크 없음).
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()

    override private init() {
        super.init()
        synth.delegate = self
    }

    /// 다 말하고 나면 세션을 꺼서 줄였던 다른 앱 소리를 돌려놓는다(안 끄면 음악이 계속 작았다).
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in
            guard !self.synth.isSpeaking else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func say(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        u.rate = 0.52
        synth.speak(u)
    }

    /// 5의 배수와 목표 도달 때만 말한다. 매번 말하면 시끄럽다.
    static func repLine(count: Int, target: Int) -> String? {
        if count == target { return "\(count)번. 목표 다 했어요" }
        if count > 0 && count % 5 == 0 { return "\(count)번" }
        return nil
    }
}
