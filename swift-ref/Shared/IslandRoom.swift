import ActivityKit
import AppIntents
import CryptoKit
import Foundation

/// The room somebody is in, for the Dynamic Island and the lock screen. The app keeps it up to date while it runs in the
/// background, and brings the words along in its own language.
struct IslandRoom: ActivityAttributes {
    /// The microphone of this player.
    enum Mic: String, Codable, Hashable { case off, live }

    struct Words: Codable, Hashable {
        var mute: String
        var speak: String
        var leave: String
        /// Above the time that is left, or when the app could not tell anything new for a while.
        var back: String
    }

    struct ContentState: Codable, Hashable {
        var game: String
        var room: String
        /// "3/8"
        var seats: String
        /// Names of shared pictures.
        var cover: String?
        var faces: [String] = []
        /// Nil in a room without voice, or for somebody who may only listen.
        var mic: Mic?
        /// Somebody else talks right now.
        var isTalking = false
        /// Then the room closes, unless its host is back.
        var deadline: Date?
        var words: Words
        var isRTL = false
    }

    let game: String
    let room: String

    var address: URL? { URL(string: "onvo://games/\(game)/rooms/\(room)") }
}

/// Small pictures that the app puts there for its widgets. A widget can not load anything from the network.
enum SharedPictures {
    /// Pixels for one point of a phone.
    static let scale: CGFloat = 3

    static func name(_ url: URL) -> String {
        SHA256.hash(data: Data(url.absoluteString.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + (url.fragment == "business" ? square : "")
    }

    /// The picture of a business or a crew.
    static func isSquare(_ name: String) -> Bool { name.hasSuffix(square) }
    private static let square = "-square"
}

/// What can be pressed on it. The system runs these inside the app.
@MainActor
enum RoomButtons {
    enum Button { case mute, speak, leave }

    /// Set by the app as soon as it runs.
    static var press: ((Button) async -> Void)?

    static func pressed(_ button: Button) async {
        if let press { return await press(button) }
        // The app was closed and with it the room. Nothing is left to control.
        for activity in Activity<IslandRoom>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}

struct MuteInRoom: LiveActivityIntent {
    static let title: LocalizedStringResource = "Mute"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await RoomButtons.pressed(.mute)
        return .result()
    }
}

/// Opens the app too: the phone lets nobody listen in from a screen that the app is not on.
struct SpeakInRoom: LiveActivityIntent {
    static let title: LocalizedStringResource = "Speak"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await RoomButtons.pressed(.speak)
        return .result()
    }
}

struct LeaveRoom: LiveActivityIntent {
    static let title: LocalizedStringResource = "Leave"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await RoomButtons.pressed(.leave)
        return .result()
    }
}
