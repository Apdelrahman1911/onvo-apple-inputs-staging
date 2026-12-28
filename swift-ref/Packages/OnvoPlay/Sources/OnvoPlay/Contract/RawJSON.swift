import Foundation

/// A JSON value kept as its source text.
///
/// Games compare and iterate what they receive, so payloads cross the app untouched:
/// key order and number spelling stay exactly as the sender wrote them.
public struct RawJSON: Sendable, Hashable, CustomStringConvertible {
    public let text: String

    /// For text that came out of a JSON encoder or a parser. Nothing is checked.
    public init(trusted text: String) {
        self.text = text
    }

    public static let null = RawJSON(trusted: "null")

    public var description: String { text }
    public var byteCount: Int { text.utf8.count }
}

extension RawJSON {
    // String equality treats different spellings of one letter as equal. JavaScript does not,
    // and a state that differs only there is still a new state.
    public static func == (left: RawJSON, right: RawJSON) -> Bool {
        left.text.utf8.elementsEqual(right.text.utf8)
    }
}
