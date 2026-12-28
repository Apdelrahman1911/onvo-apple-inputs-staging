import OnvoPlay

/// What the microphone button over the game shows and does.
enum MicState: Equatable {
    /// The room has no voice for this seat.
    case hidden
    /// Voice needs a room hosted with ONVO Plus.
    case plus
    case listenOnly
    case off
    /// Asked for, not sending yet. A tap takes it back.
    case opening
    case live

    init(room: RoomSnapshot?, mic: VoiceModel.Mic, offersPlus: Bool) {
        guard let room, room.isAudible else {
            self = offersPlus ? .plus : .hidden
            return
        }
        guard room.audience.canSpeak else {
            self = .listenOnly
            return
        }
        switch mic {
        case .off: self = .off
        case .opening: self = .opening
        case .live: self = .live
        }
    }
}

/// One line about voice, in the room tab.
enum VoiceStatus: Equatable {
    case off, reconnecting, failed(VoiceIssue), connecting, listenOnly, live, starting, micOff
    /// A call has the audio, or it was paused from the lock screen.
    case interrupted, paused

    init(room: RoomSnapshot, link: VoiceModel.Link, mic: VoiceModel.Mic,
         isInterrupted: Bool = false, isPaused: Bool = false) {
        guard room.isAudible else {
            self = .off
            return
        }
        if room.status == .reconnecting {
            self = .reconnecting
            return
        }
        if isInterrupted || isPaused {
            self = isInterrupted ? .interrupted : .paused
            return
        }
        switch link {
        case .reconnecting: self = .reconnecting
        case .failed(let issue): self = .failed(issue)
        case .off, .connecting: self = .connecting
        // The room replaces its audio channel all the time. That is not worth a word.
        case .connected, .rotating:
            if !room.audience.canSpeak {
                self = .listenOnly
            } else {
                switch mic {
                case .live: self = .live
                case .opening: self = .starting
                case .off: self = .micOff
                }
            }
        }
    }
}

enum PlusOffer {
    /// Alone, the microphone explains what voice needs. In a room the room's own plan
    /// decides, and everyone in it sees the same.
    static func applies(room: RoomSnapshot?, isOnline: Bool, hasInvite: Bool) -> Bool {
        guard let room else { return isOnline && !hasInvite }
        guard let policy = room.policy else { return false }
        return policy.tier == "free" && !policy.voiceIncluded && !room.voice && !room.voiceAvailable
    }
}
