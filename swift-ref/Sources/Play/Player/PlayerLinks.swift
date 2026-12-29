import SwiftUI
import OnvoPlay

/// Ways from the player to the rest of the app. The router minimizes a running game before
/// it opens something, and the game's room and voice go on meanwhile. The player's own sheet
/// can also be open above a minimized game, so everything here closes it first.
@MainActor
struct PlayerLinks {
    let router: AppRouter
    let play: PlayCenter
    let session: PlaySession

    static let voicePlans = MembershipFocus(plan: .plus, topic: .voice)

    func openGame() {
        session.panel = nil
        router.open(.game(GameTarget(session.game)))
    }

    /// Over the app and not over the game: from there a guest may want to sign in, which ends the game of the guest.
    func openPlansAsGuest() {
        afterSheet {
            router.makeRoom()
            router.present(.membership(Self.voicePlans))
        }
    }

    /// The game of a guest ends with the guest, so it opens again for the member.
    /// - Parameter room: an invitation that waits. It is shown again instead, with its own way in.
    func signIn(for room: String? = nil) {
        let request = PlayRequest(game: session.game, isPreview: session.isPreview)
        afterSheet {
            router.makeRoom()
            router.asMember(.join) { [router, play] in
                Task {
                    await play.accountChanged()
                    if let room {
                        router.present(.roomPreview(RoomTarget(id: room, game: GameTarget(request.game))))
                    } else {
                        play.open(request)
                    }
                }
            }
        }
    }

    /// The room went on without this player. Its own page knows whether the seat is still there.
    func returnToRoom() {
        guard let room = session.missedRoom else { return }
        let target = RoomTarget(id: room.id, game: GameTarget(session.game))
        play.close()
        router.present(.roomPreview(target))
    }

    /// A pasted invitation to a room of another game.
    func open(_ link: AppLink) { afterSheet { router.open(link) } }

    /// The app can show one sheet at a time, so the player's own one leaves first.
    private func afterSheet(_ action: @escaping () -> Void) {
        guard session.panel != nil else { return action() }
        session.panel = nil
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            action()
        }
    }
}

private struct PlayerLinksKey: EnvironmentKey {
    static let defaultValue: PlayerLinks? = nil
}

extension EnvironmentValues {
    /// Nil outside of the player.
    var playerLinks: PlayerLinks? {
        get { self[PlayerLinksKey.self] }
        set { self[PlayerLinksKey.self] = newValue }
    }
}
