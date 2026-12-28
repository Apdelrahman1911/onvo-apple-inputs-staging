#if canImport(LiveKit)
import Foundation
import LiveKit
import OnvoPlay
import os

/// The shared audio engine of LiveKit, and whether it may use the microphone.
///
/// LiveKit starts and stops recording by itself around publishing and repairs. None of that
/// can switch the microphone on here: the engine's input is available only between
/// `openInput` and `closeInput`, so muted is muted, and the system's orange dot goes out
/// with the tap.
///
/// Its calls block until WebRTC's thread has restarted the hardware, a tenth of a second or
/// more, so they run on a queue of their own and never on the main thread. Everything that
/// changes a wish joins the queue before it returns. The order of the taps is the order here.
final class LiveKitEngine: Sendable {
    /// The phone's own voice processing: echo cancellation, noise suppression and gain.
    static let capture = AudioCaptureOptions(echoCancellation: true, autoGainControl: true, noiseSuppression: true)

    // Shared like the engine: a game that closes and the next one keep their order.
    // The wishes are only touched on the queue. LiveKit is never asked for them, because it
    // keeps its old answer when a change fails, and that answer could be an open microphone.
    private static let queue = DispatchQueue(label: "me.onvo.voice.engine", qos: .userInitiated)
    private nonisolated(unsafe) static var isPrepared = false
    private nonisolated(unsafe) static var isInputWanted = false
    private nonisolated(unsafe) static var isSuspended = false

    private static let log = Logger(subsystem: "me.onvo.app", category: "voice")

    private let session: AudioSessionController
    private let observer: SessionObserver

    init(session: AudioSessionController) {
        self.session = session
        observer = SessionObserver(session: session)
    }

    /// A room starts to use the audio. What the last one left behind does not count.
    func begin() {
        Self.queue.async {
            Self.isInputWanted = false
            Self.isSuspended = false
            Self.update()
        }
    }

    /// Hands the audio session to us. LiveKit makes its shared objects here, off the main
    /// thread, and only when a room has voice.
    func prepare() async {
        await run { [observer] in
            if !Self.isPrepared {
                Self.isPrepared = true
                // Its details name servers and seats.
                LiveKitSDK.setLogLevel(.warning)
                LiveKitSDK.prepare()
                AudioManager.shared.audioSession.isAutomaticConfigurationEnabled = false
            }
            AudioManager.shared.set(engineObservers: [observer, AudioManager.shared.mixer])
            Self.update()
        }
    }

    // MARK: Input

    func openInput() {
        Self.queue.async {
            Self.isInputWanted = true
            Self.update()
        }
    }

    func closeInput() {
        Self.queue.async { [session] in
            // A refused permission opened nothing, and closing would interrupt the voices.
            guard Self.isInputWanted else { return }
            Self.isInputWanted = false
            Self.halt()
            Self.attempt("stop") { try AudioManager.shared.stopLocalRecording() }
            Self.update()
            // Only now: the session must not change under an open microphone.
            session.microphoneClosed()
        }
    }

    // MARK: Interruptions

    /// A call has the audio. Without this LiveKit would start the engine by itself at the
    /// end of the call, with the microphone, before anybody could decide about it.
    func suspend() {
        Self.queue.async {
            Self.isSuspended = true
            Self.halt()
        }
    }

    /// - Parameter failed: called when the microphone was wanted and did not come back.
    func resume(failed: @escaping @Sendable () -> Void) {
        Self.queue.async {
            Self.isSuspended = false
            if !Self.update(), Self.isInputWanted { failed() }
        }
    }

    /// Replaces an engine that died with the media services.
    func rebuild() {
        Self.queue.async {
            Self.halt()
            Self.update()
        }
    }

    // MARK: Helpers

    /// Returns when everything asked for so far is done.
    func settle() async { await run {} }

    /// For other blocking calls that belong in the same order, such as the volume of a voice.
    func perform(_ work: @escaping @Sendable () -> Void) { Self.queue.async(execute: work) }

    static func issue(for error: any Error) -> VoiceIssue {
        if let issue = error as? VoiceIssue { return issue }
        return switch (error as? LiveKitError)?.type {
        case .deviceAccessDenied: .microphoneDenied
        case .deviceNotFound: .microphoneMissing
        // The session or the engine was refused: a call or another app holds the microphone.
        case .audioSession, .audioEngine: .microphoneBusy
        default: .microphoneFailed
        }
    }

    private func run(_ work: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { continuation in
            Self.queue.async {
                work()
                continuation.resume()
            }
        }
    }

    /// Throws the engine away, microphone included. LiveKit undoes a change that fails, and
    /// this one can not: it starts nothing. Going from both to output alone could fail, for
    /// example during a call, and would leave the microphone on.
    private static func halt() {
        guard isPrepared else { return }
        setAvailable(input: false, output: false)
    }

    /// Starts what is wanted, and what was asked for while the engine was away.
    @discardableResult
    private static func update() -> Bool {
        guard isPrepared, !isSuspended else { return true }
        return setAvailable(input: isInputWanted, output: true)
    }

    @discardableResult
    private static func setAvailable(input: Bool, output: Bool) -> Bool {
        attempt("availability") {
            try AudioManager.shared.setEngineAvailability(AudioEngineAvailability(isInputAvailable: input, isOutputAvailable: output))
        }
    }

    @discardableResult
    private static func attempt(_ name: StaticString, _ work: () throws -> Void) -> Bool {
        do {
            try work()
            return true
        } catch {
            log.error("Audio engine: \(name, privacy: .public) failed, \((error as NSError).code, privacy: .public)")
            return false
        }
    }
}
#endif
