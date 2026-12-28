/// Why nobody can be heard, or why the microphone is off.
public enum VoiceIssue: Error, Sendable, Equatable {
    /// The room gave no grant.
    case access
    /// The voice service could not be reached.
    case signal
    /// The service answered, but no audio could flow.
    case media
    case ended
    case offline

    case microphoneDenied, microphoneMissing, microphoneBusy
    /// A call or another app took the microphone for longer than a moment.
    case microphoneInterrupted
    case microphoneFailed
    /// It is open, but the room does not get its audio.
    case sendFailed
    case listenOnly
}
