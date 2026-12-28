import Foundation
import OnvoPlay

extension PlayGame {
    /// - Parameter isPreview: a build that is not in the Store. It runs alone, with saves of its own.
    init(_ game: Game, isPreview: Bool = false) {
        self.init(id: game.id, version: game.version, sha256: game.sha256, pageURL: game.pageUrl,
                  title: game.title, online: game.online && !isPreview, allowsGuests: game.allowsGuests,
                  pointerLock: game.pointerLock,
                  layout: Layout(rawValue: game.player.layout.rawValue) ?? .immersive,
                  orientation: Orientation(rawValue: game.player.orientation.rawValue) ?? .any,
                  roomStartsFromSolo: game.player.roomStart == .solo, isPreview: isPreview || game.isLink)
    }
}
