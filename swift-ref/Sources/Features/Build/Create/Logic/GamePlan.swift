import Foundation

/// The idea for a new game, with a game and a picture to go with it. It is kept on this phone until
/// it becomes a chat with the AI.
struct GamePlan: Codable, Equatable, Sendable {
    /// A Store game to start from. The AI only gets its address: nothing is copied.
    struct Reference: Codable, Equatable, Sendable {
        let id: String
        var title: String?
        var cover: String?
        var creator: String?

        init(id: String, title: String? = nil, cover: String? = nil, creator: String? = nil) {
            self.id = id
            self.title = title
            self.cover = cover
            self.creator = creator
        }

        init(_ game: GameRef) { self.init(id: game.id, title: game.title, cover: game.image, creator: game.creator) }
    }

    static let ideaLimit = 1000

    var idea = ""
    var reference: Reference?
    var hasPicture = false

    var isEmpty: Bool { self == GamePlan() }
    /// There is something to build.
    var hasIdea: Bool { !idea.allSatisfy(\.isWhitespace) || reference != nil }
}

extension String {
    /// Cut at a whole character when it is longer than the API allows. Outer spaces stay,
    /// because somebody is still typing.
    func clipped(to limit: Int) -> String {
        guard apiLength > limit else { return self }
        var length = 0
        return String(prefix { character in
            length += character.utf16.count
            return length <= limit
        })
    }
}

/// Rolls an idea that is not the one before.
struct IdeaDice {
    private(set) var last: Int?

    mutating func roll(_ count: Int, using generator: inout some RandomNumberGenerator) -> Int {
        let choices = (0..<count).filter { $0 != last || count == 1 }
        last = choices.randomElement(using: &generator)
        return last ?? 0
    }

    mutating func roll(_ count: Int) -> Int {
        var generator = SystemRandomNumberGenerator()
        return roll(count, using: &generator)
    }

    /// Chosen by hand. The dice then shows another one.
    mutating func pick(_ index: Int) { last = index }
}
