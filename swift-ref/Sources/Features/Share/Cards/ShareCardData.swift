import SwiftUI
import UIKit

/// The content rendered onto a share card — independent of which template draws
/// it. Templates receive this and a `CardPalette`; nothing else.
struct ShareCardData {
    enum Kind { case post, profile }

    let kind: Kind
    let displayName: String
    let username: String
    let verified: Bool
    /// The author's avatar (answerer / profile owner).
    let avatar: UIImage?
    /// The ONVO Guest avatar that asked the question (the real image used in the
    /// post, not a stand-in icon). Nil → a neutral guest glyph.
    let guestAvatar: UIImage?
    /// Answer body (posts) or bio/tagline (profiles).
    let headline: String?
    /// The anonymous question (Q&A posts).
    let question: String?

    var hasQuestion: Bool { !(question ?? "").isEmpty }
    var initial: String { String(displayName.first.map(String.init)?.uppercased() ?? "?") }
    var handle: String { "@\(username)" }
    var footer: String { "onvo.me/\(username)" }
}
