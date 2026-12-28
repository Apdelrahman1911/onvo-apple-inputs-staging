import Foundation

/// An idea to try.
enum IdeaPreset: String, CaseIterable, Sendable, Identifiable {
    case wave, rally, skate, hide

    var id: Self { self }
    var titleKey: String { "agents.idea.\(rawValue).title" }
    var textKey: String { "agents.idea.\(rawValue).text" }
}
