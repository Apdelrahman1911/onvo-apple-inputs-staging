import Foundation

extension BadgeArtwork {
    /// The layers of a seal on a 32 by 32 canvas, copied from
    /// `apps/web/components/dashboard/client/badges.js`. The second layer is the glyph;
    /// a third one is cut out of it in the color of the seal.
    var layers: [String] {
        switch self {
        case .plus, .business:
            [Self.seal, "m8 16 2.7-2.7 3.6 3.6L22 9.2l2.7 2.7-10.4 10.4z"]
        // A shield with a crown for its upper edge.
        case .crew:
            ["M3.2 6.9c0-1.3 1.5-2 2.5-1.1l4.6 4.2 4.1-6.9c.7-1.2 2.5-1.2 3.2 0l4.1 6.9 4.6-4.2c1-.9 2.5-.2 2.5 1.1v9.6c0 6.6-4.6 11-11.5 13.9-.8.3-1.8.3-2.6 0C7.8 27.5 3.2 23.1 3.2 16.5Z",
             "m9.2 18.2 2.3-2.3 3.3 3.3 6.2-6.3 2.3 2.3-8.5 8.6z"]
        case .creator:
            [Self.seal,
             "M11 10h10c2 0 3.4 1.8 4 5l1 5a2.3 2.3 0 0 1-4 2l-2.7-3h-6.6L10 22a2.3 2.3 0 0 1-4-2l1-5q.8-5 4-5Z",
             "M11 12h2v2h2v2h-2v2h-2v-2H9v-2h2zM19 15a1.2 1.2 0 1 0 .01 0M22 12.5a1.2 1.2 0 1 0 .01 0"]
        case .onvo:
            ["M16 1a15 15 0 1 1 0 30 15 15 0 1 1 0-30Z",
             "M2.8 11.6h3l5.6 8 4.5-7.2a6.8 6.8 0 1 1 .3 7.9l1.8-1.8a4.25 4.25 0 1 0 0-4.8l-5.8 8.9h-1.9ZM9.7 9.5h2.8v2.8H9.7Z"]
        case .arcade:
            ["M10 2h12q8 0 8 8v12q0 8-8 8H10q-8 0-8-8V10q0-8 8-8Z",
             "M6 9h20v14h-5l-2-3h-6l-2 3H6Z",
             "M10 11h2v2h2v2h-2v2h-2v-2H8v-2h2ZM20 12h3v3h-3Zm-3 3h3v3h-3Z"]
        case .crown:
            ["M16 1l4 2.7 4.8-.1 1.4 4.6 4 2.8-1.5 5 1.5 5-4 2.8-1.4 4.6-4.8-.1-4 2.7-4-2.7-4.8.1-1.4-4.6-4-2.8 1.5-5-1.5-5 4-2.8 1.4-4.6 4.8.1Z",
             "M5 10l6.5 4.5L16 7l4.5 7.5L27 10l-3.5 11h-15ZM9 23h14v2H9Z"]
        case .play:
            [Self.seal, "M11 8.95Q11 7 12.9 8L25 14.8q2 1.2 0 2.4L12.9 24Q11 25 11 23.05Z"]
        }
    }

    static let canvas: CGFloat = 32

    private static let seal = """
    M12.9 2.8a4.5 4.5 0 0 1 6.2 0l1 1a3 3 0 0 0 2.2.9h1.2A4.5 4.5 0 0 1 28 9.2v1.1a3 3 0 0 0 .9 2.2l.6.6\
    a4.3 4.3 0 0 1 0 6l-.6.6a3 3 0 0 0-.9 2.1v1a4.5 4.5 0 0 1-4.5 4.5h-1.2a3 3 0 0 0-2.2.9l-1 1\
    a4.5 4.5 0 0 1-6.2 0l-1-1a3 3 0 0 0-2.2-.9H8.5A4.5 4.5 0 0 1 4 22.8v-1a3 3 0 0 0-.9-2.1l-.6-.6\
    a4.3 4.3 0 0 1 0-6l.6-.6a3 3 0 0 0 .9-2.2V9.2a4.5 4.5 0 0 1 4.5-4.5h1.2a3 3 0 0 0 2.2-.9z
    """
}
