import AVFAudio
import Foundation
import UIKit
import os

/// Owns the app's `AVAudioSession` while a room has voice.
///
/// LiveKit could do this by itself, and its automatic handling is switched off for these
/// reasons (all in 2.21, `AudioSessionEngineObserver`):
/// - It deactivates the session whenever its engine stops, which is every time the last
///   microphone in the room closes. In the background iOS would then suspend the app.
/// - It always mixes while listening, and an app that mixes never gets the lock screen.
///   While speaking it never mixes, which would stop the player's music.
/// - It keeps the call profile until the engine stops, so after one sentence the game and
///   everybody else would sound like a phone call on Bluetooth headphones.
/// - It has no answer to a reset of the media services.
///
/// The session is `playback` for listening, also with the silent switch on, because a voice
/// room is something people chose to hear, like a call. Speaking adds the voice processing
/// of `playAndRecord` with `voiceChat`.
///
/// Thread safety: everything mutable is touched on `queue`. The audio engine's thread waits
/// for that queue in `prepare`, so nothing here may call into LiveKit.
final class AudioSessionController: @unchecked Sendable {
    enum Event: Sendable {
        case interrupted
        case resumed(after: Duration, asAsked: Bool)
        /// The media services restarted. Every audio object made before is dead.
        case reset
        case inputLost
        case output(String?)
    }

    private enum Use { case listening, speaking }

    /// Voice is off or a call has the audio: no engine may start now.
    private struct Unavailable: Error {}

    private struct Setup: Equatable {
        let category: AVAudioSession.Category
        let mode: AVAudioSession.Mode
        let options: AVAudioSession.CategoryOptions
    }

    /// People answer each other within seconds. Only after that is it worth the short gap
    /// of a switch back to full sound quality.
    private static let speakingRest = 10.0
    private static let releaseAttempts = 20
    private static let releasePause = 0.1
    /// An interruption by a call or Siri needs a moment to look like one.
    private static let takeoverDelay = 2.0

    /// Shared, because there is one audio session: while one game closes, the next may start.
    private static let queue = DispatchQueue(label: "me.onvo.voice.session", qos: .userInitiated)
    /// Who used the audio last. Only that one may release it.
    private nonisolated(unsafe) static weak var owner: AudioSessionController?

    private let session = AVAudioSession.sharedInstance()
    private let queue = AudioSessionController.queue
    private let log = Logger(subsystem: "me.onvo.app", category: "voice")
    private let silence = SilentOutput()
    private let notifications = NotificationTokens()
    private let report: @Sendable (Event) -> Void

    /// Nil while voice does not need the audio.
    private var use: Use?
    /// Another app plays music. Voice joins it instead of stopping it, and that app keeps
    /// the lock screen. Without music the session does not mix, or iOS would not show the room.
    private var mixes = false
    private var active: Setup?
    /// The category set last, to know at the end whether it is still ours.
    private var category: AVAudioSession.Category?
    private var interruptedAt: ContinuousClock.Instant?
    private var rest: DispatchWorkItem?

    /// - Parameter report: called on any thread.
    init(report: @escaping @Sendable (Event) -> Void) {
        self.report = report
        observe()
    }

    // MARK: Use

    func start() {
        queue.async { [self] in
            guard use == nil else { return }
            use = .listening
            Self.owner = self
            mixes = session.secondaryAudioShouldBeSilencedHint
            // Ringing shows as a banner and does not cut the conversation.
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            // Since iOS 17 unplugged headphones interrupt what is on the lock screen, and that
            // interruption has no end. A conversation goes on through the speaker, like a call.
            try? session.setPrefersInterruptionOnRouteDisconnect(false)
            // The game's haptics would otherwise stop with the first word.
            try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            do {
                try activate()
            } catch {
                // A call is on. Voice starts when it ends.
                log.notice("Audio is taken: \((error as NSError).code, privacy: .public)")
                interrupt()
            }
            report(.output(outputName))
        }
    }

    /// Called by the audio engine before it starts, on its own thread.
    func prepare(recording: Bool) throws {
        try queue.sync {
            guard use != nil, interruptedAt == nil else { throw Unavailable() }
            if recording {
                rest?.cancel()
                use = .speaking
            }
            do {
                try activate()
            } catch {
                // Without the microphone listening may still work. Without that, somebody
                // else has the audio.
                use = .listening
                if !recording { interrupt() }
                throw error
            }
        }
    }

    /// Tries to end an interruption whose end was never announced.
    func reclaim() { onQueue { $0.resume(asAsked: true) } }

    func microphoneClosed() {
        queue.async { [self] in
            guard use == .speaking else { return }
            rest?.cancel()
            let rest = DispatchWorkItem { [weak self] in
                guard let self, use == .speaking else { return }
                use = .listening
                if interruptedAt == nil { try? activate() }
            }
            self.rest = rest
            queue.asyncAfter(deadline: .now() + Self.speakingRest, execute: rest)
        }
    }

    /// Lets go of the audio completely. Call it after the last connection is closed.
    func stop() {
        queue.async { [self] in
            use = nil
            interruptedAt = nil
            rest?.cancel()
            silence.stop()
            release(attemptsLeft: Self.releaseAttempts)
        }
    }

    /// The system refuses while the engine winds down, which takes a few buffers.
    private func release(attemptsLeft: Int) {
        guard use == nil, Self.owner === self else { return }
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } catch where attemptsLeft > 0 {
            queue.asyncAfter(deadline: .now() + Self.releasePause) { [self] in release(attemptsLeft: attemptsLeft - 1) }
            return
        } catch {
            log.error("Audio was not released: \((error as NSError).code, privacy: .public)")
        }
        // Games without voice respect the silent switch and other apps. When the category is
        // no longer ours, somebody has already chosen the next one.
        if session.category == category { try? session.setCategory(.ambient) }
        category = nil
        active = nil
    }

    // MARK: Configuration

    private var setup: Setup {
        let mixing: AVAudioSession.CategoryOptions = mixes ? [.mixWithOthers] : []
        guard use == .speaking else { return Setup(category: .playback, mode: .default, options: mixing) }
        return Setup(category: .playAndRecord, mode: .voiceChat,
                     options: mixing.union([.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .allowAirPlay]))
    }

    private func activate() throws {
        let setup = setup
        if setup != active {
            active = nil
            try session.setCategory(setup.category, mode: setup.mode, options: setup.options)
            category = setup.category
            // The buffer WebRTC works with. A hint: the hardware may choose another one.
            try? session.setPreferredIOBufferDuration(0.02)
            try session.setActive(true)
            active = setup
        }
        try? silence.start()
    }

    // MARK: System

    private func observe() {
        notifications.observe(AVAudioSession.interruptionNotification, object: session) { [weak self] note in
            let info = note.userInfo ?? [:]
            let kind = (info[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            self?.onQueue { $0.handleInterruption(kind, asAsked: options.contains(.shouldResume)) }
        }
        notifications.observe(AVAudioSession.routeChangeNotification, object: session) { [weak self] _ in
            self?.onQueue { $0.handleRouteChange() }
        }
        notifications.observe(AVAudioSession.mediaServicesWereResetNotification, object: session) { [weak self] _ in
            self?.onQueue { $0.rebuild() }
        }
        notifications.observe(UIApplication.didBecomeActiveNotification) { [weak self] _ in
            self?.onQueue { $0.resume(asAsked: true) }
        }
        notifications.observe(.AVAudioEngineConfigurationChange) { [weak self] _ in
            self?.onQueue { if $0.interruptedAt == nil { try? $0.silence.start() } }
        }
    }

    /// Nothing of this matters while voice is off.
    private func onQueue(_ work: @escaping @Sendable (AudioSessionController) -> Void) {
        queue.async { [self] in if use != nil { work(self) } }
    }

    private func handleInterruption(_ kind: AVAudioSession.InterruptionType?, asAsked: Bool) {
        switch kind {
        case .began:
            interrupt()
            queue.asyncAfter(deadline: .now() + Self.takeoverDelay) { [weak self] in self?.joinMusic() }
        case .ended:
            resume(asAsked: asAsked)
        default:
            break
        }
    }

    private func interrupt() {
        guard interruptedAt == nil else { return }
        interruptedAt = .now
        active = nil
        report(.interrupted)
    }

    /// The player started music in another app. Unlike a call it may never end, so voice
    /// goes on together with it. It keeps mixing after that: the music was a choice.
    ///
    /// Only listening comes back. The sound could also be a conversation in another app, and
    /// nobody there agreed to be heard here.
    private func joinMusic() {
        guard use != nil, interruptedAt != nil, session.secondaryAudioShouldBeSilencedHint else { return }
        let mixedBefore = mixes
        mixes = true
        resume(asAsked: false)
        if interruptedAt != nil { mixes = mixedBefore }
    }

    /// Fails quietly during a call. The end of the call or the return to the app tries again.
    private func resume(asAsked: Bool) {
        guard let since = interruptedAt else { return }
        guard (try? activate()) != nil else { return }
        interruptedAt = nil
        report(.resumed(after: since.duration(to: .now), asAsked: asAsked))
    }

    private func rebuild() {
        active = nil
        silence.stop()
        if interruptedAt == nil { try? activate() }
        report(.reset)
    }

    private func handleRouteChange() {
        report(.output(outputName))
        if use == .speaking, !session.isInputAvailable { report(.inputLost) }
    }

    private var outputName: String? { session.currentRoute.outputs.first?.portName }
}
