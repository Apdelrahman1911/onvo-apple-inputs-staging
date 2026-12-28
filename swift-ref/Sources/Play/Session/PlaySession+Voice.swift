import Foundation
import OnvoPlay

/// What the room voice tells the session.
extension PlaySession {
    /// The chosen volumes belong to accounts, and only the room knows who sits where.
    func recognizeVoices() { voice.recognize(people.mapValues(\.id)) }

    /// With the room open its voice box says it.
    func voiceChanged(_ news: VoiceModel.News) {
        guard room != nil, panel != .room else { return }
        switch news {
        case .failed(let issue):
            if !isInFront { missedVoice = issue }
            // iOS asks for the microphone only once.
            let action = issue == .microphoneDenied
                ? PlayNotice.Action(title: tr("player.voice.openSettings")) { [voice] in voice.openMicrophoneSettings() } : nil
            notice = PlayNotice(text: tr(PlayerWords.voiceIssue(issue)), icon: .micOff, tone: .bad, action: action)
            Haptics.play(.failure)
        case .paused:
            notice = PlayNotice(text: tr("player.voice.offline"), icon: .headphones,
                                action: PlayNotice.Action(title: tr("player.voice.listen")) { [voice] in voice.retry() })
        }
    }

    /// Somebody who talked with the phone in a pocket has to know that nobody hears them any more.
    func tellMissedVoice() {
        guard let missed = missedVoice else { return }
        missedVoice = nil
        guard room != nil, voice.canSpeak, voice.mic == .off else { return }
        voiceChanged(.failed(missed.afterReturn(voice.link)))
    }
}

extension VoiceIssue {
    /// What is still true of it later. Voices that came back leave only a closed microphone.
    func afterReturn(_ link: VoiceModel.Link) -> VoiceIssue {
        if case .failed(let issue) = link { return issue }
        return switch self {
        case .access, .signal, .media, .ended, .offline: .microphoneInterrupted
        default: self
        }
    }
}
