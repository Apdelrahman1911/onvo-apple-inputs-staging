import Foundation

/// What the engine needs to know about a published game or a private build.
public struct PlayGame: Sendable, Hashable, Identifiable {
    public enum Layout: String, Sendable, Codable { case immersive, standard, portrait, minimal }
    public enum Orientation: String, Sendable, Codable { case any, portrait, landscape }

    public let id: String
    public var version: Int?
    /// SHA-256 of the bundle, in lowercase hex. The bytes are checked before every run.
    public var sha256: String?
    /// The published files on the edge. Only the inert bundle is read from it.
    public var pageURL: URL?
    public var title: String
    public var online: Bool
    public var allowsGuests: Bool
    public var pointerLock: Bool
    public var layout: Layout
    public var orientation: Orientation
    /// A new room starts from the player's own solo save.
    public var roomStartsFromSolo: Bool
    /// A private preview or play link: device saves only, no plays, no release updates.
    public var isPreview: Bool

    public init(id: String, version: Int? = nil, sha256: String? = nil, pageURL: URL? = nil, title: String,
                online: Bool = false, allowsGuests: Bool = true, pointerLock: Bool = false,
                layout: Layout = .immersive, orientation: Orientation = .any,
                roomStartsFromSolo: Bool = false, isPreview: Bool = false) {
        self.id = id
        self.version = version
        self.sha256 = sha256
        self.pageURL = pageURL
        self.title = title
        self.online = online
        self.allowsGuests = allowsGuests
        self.pointerLock = pointerLock
        self.layout = layout
        self.orientation = orientation
        self.roomStartsFromSolo = roomStartsFromSolo
        self.isPreview = isPreview
    }
}
