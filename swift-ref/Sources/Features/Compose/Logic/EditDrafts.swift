import Foundation

/// The changed words of own posts that are not saved yet. A link or a push closes the sheet
/// without asking, and the next one goes on where it stopped. Kept until the app ends.
@MainActor
enum EditDrafts {
    private struct Draft {
        let original: String
        let text: String
    }

    private static var drafts: [String: Draft] = [:]

    /// Nil when nothing waits, or when the post was changed elsewhere since.
    static func text(for message: String, original: String) -> String? {
        drafts[message].flatMap { $0.original == original ? $0.text : nil }
    }

    static func keep(_ text: String, for message: String, original: String) {
        drafts[message] = text == original ? nil : Draft(original: original, text: text)
    }

    static func forget(_ message: String) { drafts[message] = nil }
    /// For signing out.
    static func forgetAll() { drafts = [:] }
}
