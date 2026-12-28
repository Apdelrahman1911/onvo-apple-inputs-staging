import Foundation
import Observation
import OnvoPlay
import UIKit

/// Screens name it without importing the package.
typealias VoiceIssue = OnvoPlay.VoiceIssue

/// Voice of the current room. Listening starts by itself when the room has voice.
/// Only a tap on the microphone starts capture, and every end of it is immediate.
///
/// The rules are in `VoiceDriver` and `VoiceMachine`. This is their observable face, plus
/// what only an app has: the lock screen, the background and the network.
@MainActor @Observable
final class VoiceModel {
    typealias Link = VoiceMachine.Link
    typealias Mic = VoiceMachine.Mic

    /// Something the player should hear about, also with the room closed.
    enum News: Equatable {
        /// The microphone went off, or the voices did while it was on.
        case failed(VoiceIssue)
        /// The pause button outside the app was used, and the room is quiet now.
        case paused

        /// - Parameter after: what the screen showed until now.
        init?(issue: VoiceIssue?, link: Link, isPaused: Bool,
              after oldIssue: VoiceIssue?, _ oldLink: Link, wasPaused: Bool, wasMicOn: Bool) {
            if let issue, issue != oldIssue {
                self = .failed(issue)
            } else if case .failed(let issue) = link, link != oldLink, wasMicOn {
                // Somebody who only listens finds the reason in the room.
                self = .failed(issue)
            } else if isPaused, !wasPaused {
                self = .paused
            } else {
                return nil
            }
        }
    }

    private(set) var link: Link = .off
    private(set) var mic: Mic = .off
    /// Loudness of the own microphone, 0 to 1, already smoothed for display. It moves only
    /// while a view runs `watchLevel()`.
    private(set) var level: Double = 0
    private(set) var speaking: Set<String> = []
    /// Seats with an open microphone.
    private(set) var openMics: Set<String> = []
    /// Seats connected to the audio channel, including the own one.
    private(set) var listeners: Set<String> = []
    /// Seats this player does not want to hear. Local, and forgotten with the room.
    private(set) var silenced: Set<String> = []
    /// Loudness by seat, 0 to 2. Seats that sound as they were sent are absent.
    private(set) var volumes: [String: Double] = [:]
    /// Set after a refused or lost microphone, until the next attempt.
    private(set) var micIssue: VoiceIssue?
    /// The room lets this seat speak.
    private(set) var canSpeak = false
    /// Name of the current output, such as "AirPods" or "Speaker".
    private(set) var output: String?
    /// A call, Siri or an alarm has the audio for now.
    private(set) var isInterrupted = false
    /// Paused from the lock screen or the headphones. `retry()`, a tap on the microphone or
    /// opening the app ends it.
    private(set) var isPaused = false

    @ObservationIgnored var onNews: (News) -> Void = { _ in }
    /// `keepsAppRunning` may have changed.
    @ObservationIgnored var onActivity: () -> Void = {}
    @ObservationIgnored private let driver: VoiceDriver
    @ObservationIgnored private let nowPlaying = NowPlayingRoom()
    @ObservationIgnored private let network = NetworkWatch()
    @ObservationIgnored private let notifications = NotificationTokens()
    @ObservationIgnored private var saved: VoiceVolumes
    @ObservationIgnored private var room: NowPlayingRoom.Content?
    @ObservationIgnored private var roomID: String?
    /// Accounts by seat, for the volumes that outlive the room.
    @ObservationIgnored private var accounts: [String: String] = [:]
    @ObservationIgnored private var blockedSeats: Set<String> = []
    @ObservationIgnored private var levelViewers = 0
    @ObservationIgnored private var isInBackground = false
    @ObservationIgnored private var didKeepAppRunning = false
    /// The room has a place of its own in the Dynamic Island and on the lock screen. The controls for music would be a second one.
    @ObservationIgnored var isShownInIsland = false {
        didSet { if isShownInIsland != oldValue { show() } }
    }

    /// - Parameter access: asks the room for a fresh media grant.
    init(saved: VoiceVolumes = VoiceVolumes(), access: @escaping () async throws -> RoomVoiceAccess) {
        self.saved = saved
        #if canImport(LiveKit)
        let transport: any VoiceTransport = DemoPlay.voice ?? LiveKitTransport()
        #else
        let transport: any VoiceTransport = DemoPlay.voice ?? UnavailableVoiceTransport()
        #endif
        driver = VoiceDriver(transport: transport, access: access)
        driver.onChange = { [weak self] in self?.show() }
        // Apart from everything else, which would be compared and written twelve times a second.
        driver.onLevel = { [weak self] level in self?.set(\.level, level) }
        nowPlaying.onPause = { [weak self] paused in self?.driver.setPaused(paused) }
        network.onChange = { [weak self] isOnline in self?.driver.setOnline(isOnline) }
        followApp()
    }

    /// The account that listens, for its volumes. Known before the first room.
    var owner: String? {
        get { saved.owner }
        set { saved.owner = newValue }
    }

    /// Follows the room: connects, moves to a new channel, releases the microphone, or stops.
    func update(room: RoomSnapshot?, title: String, coverURL: URL?) {
        self.room = room.map { NowPlayingRoom.Content(game: title, room: $0.name, coverURL: coverURL) }
        if roomID != room?.id {
            roomID = room?.id
            accounts = [:]
        }
        driver.update(room)
    }

    /// The room goes on with another game. The next `update` brings it, and with `keepsCall` nobody
    /// hears a gap until then. Silenced people stay silenced either way.
    func leaveGame(keepsCall: Bool) { driver.leaveGame(keepsCall: keepsCall) }

    /// The accounts behind the seats, as far as they are public. Their volumes come back.
    func recognize(_ accounts: [String: String]) {
        guard accounts != self.accounts else { return }
        let known = self.accounts
        self.accounts = accounts
        for (seat, account) in accounts where known[seat] != account {
            // A choice made before the name arrived is the newer one.
            if known[seat] == nil, let chosen = driver.volumes[seat] {
                saved[account] = chosen
            } else {
                driver.setVolume(saved[account] ?? 1, of: seat)
            }
        }
    }

    func volume(of seat: String) -> Double { volumes[seat] ?? 1 }

    /// Only this player hears the change.
    func setVolume(_ volume: Double, of seat: String) {
        driver.setVolume(volume, of: seat)
        if let account = accounts[seat] { saved[account] = driver.volumes[seat] }
    }

    /// Voice holds the audio of the device, so the app goes on in the background. During a call
    /// the audio is the call's, and the system may stop the app like any other.
    var keepsAppRunning: Bool { driver.isActive && !driver.isInterrupted }

    func toggleMic() { driver.toggleMic() }
    func retry() { driver.retry() }
    func toggleSilence(of seat: String) { driver.toggleSilence(of: seat) }

    /// Nobody has to hear an account they blocked. Unblocking brings the voice back.
    func setBlocked(_ seats: Set<String>) {
        let freed = blockedSeats.subtracting(seats)
        blockedSeats = seats
        for seat in seats where !driver.silenced.contains(seat) { driver.toggleSilence(of: seat) }
        for seat in freed where driver.silenced.contains(seat) { driver.toggleSilence(of: seat) }
    }
    /// Seat positions from the game, for rooms where voice fades with distance.
    func move(_ positions: [String: [Double]]) { driver.move(positions) }

    func stop() {
        room = nil
        driver.update(nil)
    }

    /// Keeps `level` moving while a view shows it: `.task { await voice.watchLevel() }`.
    /// Without a viewer nothing is measured.
    func watchLevel() async {
        levelViewers += 1
        updateMeter()
        defer {
            levelViewers -= 1
            updateMeter()
        }
        while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
    }

    /// The way back after `microphoneDenied`: iOS asks only once.
    func openMicrophoneSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: App

    private func followApp() {
        notifications.observe(UIApplication.didEnterBackgroundNotification) { [weak self] _ in
            MainActor.assumeIsolated { self?.setInBackground(true) }
        }
        notifications.observe(UIApplication.willEnterForegroundNotification) { [weak self] _ in
            MainActor.assumeIsolated { self?.setInBackground(false) }
        }
    }

    private func setInBackground(_ isInBackground: Bool) {
        self.isInBackground = isInBackground
        updateMeter()
        // The pause button is outside the app. Nobody should come back to a silent room
        // and have to find out why.
        if !isInBackground, isPaused { driver.setPaused(false) }
    }

    private func updateMeter() {
        driver.setMeterVisible(levelViewers > 0 && !isInBackground)
    }

    // MARK: Showing

    private func show() {
        let news = News(issue: driver.micIssue, link: driver.link, isPaused: driver.isPaused,
                        after: micIssue, link, wasPaused: isPaused, wasMicOn: mic != .off)
        set(\.link, driver.link)
        set(\.mic, driver.mic)
        set(\.speaking, driver.speaking)
        set(\.openMics, driver.openMics)
        set(\.listeners, driver.listeners)
        set(\.silenced, driver.silenced)
        set(\.volumes, driver.volumes)
        set(\.micIssue, driver.micIssue)
        set(\.canSpeak, driver.canSpeak)
        set(\.output, driver.output)
        set(\.isInterrupted, driver.isInterrupted)
        set(\.isPaused, driver.isPaused)
        nowPlaying.show(driver.isActive && !isShownInIsland ? room : nil, isPaused: driver.isPaused)
        network.setActive(driver.link != .off)
        if keepsAppRunning != didKeepAppRunning {
            didKeepAppRunning = keepsAppRunning
            onActivity()
        }
        if let news { onNews(news) }
    }

    /// A write redraws every view that reads the value, even when nothing changed.
    private func set<Value: Equatable>(_ path: ReferenceWritableKeyPath<VoiceModel, Value>, _ value: Value) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}
