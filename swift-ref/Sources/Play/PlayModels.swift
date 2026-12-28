import Foundation
import UIKit
import OnvoPlay

/// Why a game is not running.
enum PlayFailure: Error, Equatable {
    /// No connection, and this game is not stored on the device.
    case offline
    /// Removed, unpublished, or the link no longer works.
    case missing
    case region
    case signIn
    /// The phone has no room for this game.
    case storageFull
    /// The game's own code did not start in time.
    case startFailed
    /// It ran, then its page stopped.
    case stopped
    /// The play service or the download failed.
    case service
    /// The room went on with another game, and the seat could not come along.
    case leftBehind
}

/// Entering a room, from the tap to the first frame of the room.
enum RoomEntryState: Equatable {
    case idle
    case entering(creating: Bool)
    case waiting(RoomWait)

    var isBusy: Bool { self != .idle }
}

/// The host left on purpose or by accident and may still take the seat back.
struct HostReturn: Equatable {
    let roomID: String
    let deadline: Date
    /// The player themselves was the host and can return with one tap.
    let isMine: Bool
}

/// How a room ended when the player did not choose to leave.
struct RoomEnding: Equatable {
    let roomID: String
    let name: String
    /// It was the player's own room.
    var wasMine = false
    /// The service's word for it, such as `kicked`, `host_timeout` or `reconnect_failed`.
    let reason: String

    /// Nobody plays there any more. That ends the game too, until the player says how to go on.
    var isOver: Bool { PlayerWords.isRoomOver(reason) }
}

/// A short message inside the player. The player shows it, not the app-wide toast.
struct PlayNotice: Equatable, Identifiable {
    enum Tone { case info, good, bad }

    /// One button that leads to what the message is about.
    struct Action {
        let title: String
        let run: @MainActor () -> Void
    }

    let id = UUID()
    let text: String
    var icon: OnvoIcon?
    var tone: Tone = .info
    var action: Action?

    /// Time to read it, and with a button time to reach it. That takes longer without looking.
    @MainActor var stay: Duration {
        guard action != nil else { return .milliseconds(3200) }
        return UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning ? .seconds(30) : .seconds(8)
    }

    static func == (a: PlayNotice, b: PlayNotice) -> Bool { a.id == b.id }
}

/// What is open above the game. There is only one at a time, and the game has no focus meanwhile.
enum PlayerPanel: Equatable, Hashable {
    case room
    case chat
    case settings
    /// Somebody's own page, and the chat with them, in a sheet of their own.
    case profile(seat: String)
    case message(seat: String)
    /// The invitation to the current room, opened from the controls.
    case invite
    /// What ONVO Plus adds to rooms.
    case plus
}

/// Choices that stay on this device, per game.
struct PlaySettings: Codable, Equatable {
    var sound = true
    /// Camera direction, 1 is the game's own and -1 inverts it. Games receive only the sign.
    var lookX = 1.0
    var lookY = 1.0
    /// Quality choices the game offers, by its own names.
    var graphics: [String: GraphicsValue] = [:]
}
