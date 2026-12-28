import Foundation
import Observation
import OnvoPlay

/// Commands to the room and what is on its way. Switches move with the finger and go back
/// when the room refuses; everything else waits for the answer.
@MainActor @Observable
final class RoomControlModel {
    enum Switch: Hashable { case listed, approval, chat, voice }

    /// Names of running commands, such as `kick/7f2a`.
    private(set) var busy: Set<String> = []
    private var expected: [Switch: Bool] = [:]
    private(set) var error: String?
    /// Turning on voice needs a room hosted with ONVO Plus.
    var needsPlus = false

    @ObservationIgnored private let session: PlaySession
    /// Every change sends all channels, so the next one waits for the answer to the last.
    @ObservationIgnored private var channelQueue: Task<Void, Never>?

    init(session: PlaySession) { self.session = session }

    func isBusy(_ name: String) -> Bool { busy.contains(name) }
    func value(_ item: Switch, _ current: Bool) -> Bool { expected[item] ?? current }
    func clearError() { error = nil }

    func reset() {
        busy.removeAll()
        expected.removeAll()
        error = nil
        needsPlus = false
        channelQueue?.cancel()
        channelQueue = nil
    }

    func set(_ item: Switch, to value: Bool) {
        guard expected[item] == nil else { return }
        expected[item] = value
        Task {
            await send(item.command(value))
            expected[item] = nil
        }
    }

    /// - Parameter name: a command that is still running is not sent twice.
    func run(_ name: String, _ command: RoomCommand, haptic: Haptics.Kind? = nil) {
        guard busy.insert(name).inserted else { return }
        Task {
            if await send(command), let haptic { Haptics.play(haptic) }
            busy.remove(name)
        }
    }

    func edit(_ change: ChannelEdit) {
        let previous = channelQueue
        channelQueue = Task { [weak self] in
            await previous?.value
            guard !Task.isCancelled, let self, let room = session.room else { return }
            let next = change.applied(to: room.channels)
            guard next != room.channels else { return }
            await send(.channels(next))
        }
    }

    @discardableResult
    private func send(_ command: RoomCommand) async -> Bool {
        // The same refusal twice in a row has to show up twice.
        error = nil
        do {
            try await session.perform(command)
            if case .voiceEnabled = command { needsPlus = false }
            return true
        } catch {
            if (error as? PlayError)?.code == "voice_plus_required" { needsPlus = true }
            self.error = PlayerText.error(error, inRoom: true)
            Haptics.play(.failure)
            return false
        }
    }
}

private extension RoomControlModel.Switch {
    func command(_ value: Bool) -> RoomCommand {
        switch self {
        case .listed: .listed(value)
        case .approval: .approval(value)
        case .chat: .chatEnabled(value)
        case .voice: .voiceEnabled(value)
        }
    }
}
