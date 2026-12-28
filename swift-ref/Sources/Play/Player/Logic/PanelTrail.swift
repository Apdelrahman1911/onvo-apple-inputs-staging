/// The way back from a page that opened on top of another one, inside the same sheet.
enum PanelTrail {
    /// - Parameter current: where the page before led back to.
    /// - Returns: nil when the page was opened from the game itself.
    static func back(from old: PlayerPanel?, to new: PlayerPanel?, current: PlayerPanel?) -> PlayerPanel? {
        switch new {
        case nil, .room, .chat, .settings: return nil
        case .profile, .message, .plus, .invite: break
        }
        switch old {
        case .room, .chat, .settings: return old
        case .profile, .message, .plus, .invite: return current
        case nil: return nil
        }
    }
}
