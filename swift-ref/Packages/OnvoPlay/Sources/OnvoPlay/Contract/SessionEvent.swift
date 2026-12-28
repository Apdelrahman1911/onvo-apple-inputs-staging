import Foundation

/// Size of the game and the parts covered by the device or the player's controls, in CSS pixels.
public struct GameViewport: Sendable, Equatable {
    public struct Insets: Sendable, Equatable {
        public var top, right, bottom, left: Double

        public init(top: Double = 0, right: Double = 0, bottom: Double = 0, left: Double = 0) {
            self.top = top
            self.right = right
            self.bottom = bottom
            self.left = left
        }
    }

    public var width: Double
    public var height: Double
    public var insets: Insets
    public var layout: PlayGame.Layout
    public var fullscreen: Bool
    /// The player's controls are tucked away.
    public var collapsed: Bool

    public init(width: Double, height: Double, insets: Insets = Insets(), layout: PlayGame.Layout,
                fullscreen: Bool = true, collapsed: Bool = false) {
        self.width = width
        self.height = height
        self.insets = insets
        self.layout = layout
        self.fullscreen = fullscreen
        self.collapsed = collapsed
    }
}

/// Part of the shared interface a game can ask for. The player still decides what to do there.
public enum GamePanelRequest: Sendable, Equatable {
    case room
    case chat
    case profile(seat: String)
}

/// What a `GameSession` tells the app. The page gets its own messages through `GameSession.page`.
public enum SessionEvent: Sendable, Equatable {
    /// The game mounted. `graphics` lists the quality switches it offers.
    case ready(hasLook: Bool, graphics: [String])
    /// The game's own code failed to start.
    case failed
    case entering(Bool)
    case waiting(RoomWait)
    /// The player has a seat. `created` is false after joining someone else's room.
    case entered(RoomSnapshot, created: Bool)
    case room(RoomSnapshot)
    /// Back to solo. `reason` is nil when the player chose to leave. `last` is the final state.
    case left(reason: String?, last: RoomSnapshot?)
    case chat(RoomChatMessage)
    case reaction(RoomChatReaction)
    case release(ReleaseNotice)
    /// Seat positions in game units, at most every 80 ms, for voice that fades with distance.
    case positions([String: [Double]])
    case panel(GamePanelRequest)
    /// Entering a room failed.
    case entryFailed(PlayError)
}
