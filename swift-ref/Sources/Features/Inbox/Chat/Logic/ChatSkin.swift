import Foundation

/// The looks of a chat. A theme belongs to the chat, so everybody in it sees the same one. The names are those of the
/// server, see `themes.ts`.
enum ChatSkin: String, CaseIterable, Identifiable, Sendable {
    case mono, lemon, tide, ember, orchid, moss, dune, midnight, frost, cherry, arcade, aurora

    var id: Self { self }

    /// The others need Plus.
    var isFree: Bool { self == .mono || self == .lemon }

    @MainActor var name: String { tr("inbox.theme.\(rawValue)") }
}
