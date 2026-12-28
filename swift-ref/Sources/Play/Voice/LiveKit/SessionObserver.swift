#if canImport(LiveKit)
import AVFAudio
import LiveKit
import os

/// Sets up the audio session at the one moment that makes no extra gap: while the engine is
/// stopped to change between listening and speaking.
final class SessionObserver: AudioEngineObserver {
    var next: (any AudioEngineObserver)? {
        get { following.withLock { $0 } }
        set { following.withLock { $0 = newValue } }
    }

    private let following = OSAllocatedUnfairLock<(any AudioEngineObserver)?>(initialState: nil)
    private let session: AudioSessionController

    /// LiveKit's own code for a refused session. It reaches the caller as `.audioSession`.
    private static let sessionFailed = -4100

    init(session: AudioSessionController) { self.session = session }

    func engineWillEnable(_ engine: AVAudioEngine, isPlayoutEnabled: Bool, isRecordingEnabled: Bool) -> Int {
        do {
            try session.prepare(recording: isRecordingEnabled)
        } catch {
            return Self.sessionFailed
        }
        return next?.engineWillEnable(engine, isPlayoutEnabled: isPlayoutEnabled, isRecordingEnabled: isRecordingEnabled) ?? 0
    }
}
#endif
