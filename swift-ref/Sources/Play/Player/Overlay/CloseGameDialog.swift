import SwiftUI

/// Closing a game from a room asks first, and offers to put it away instead.
struct CloseGameDialog: ViewModifier {
    let session: PlaySession?
    @Binding var isPresented: Bool
    @Environment(PlayCenter.self) private var play

    func body(content: Content) -> some View {
        content.confirmationDialog(tr("player.exit.title"), isPresented: $isPresented, titleVisibility: .visible) {
            Button(tr("player.exit.stay")) { play.minimize() }
            Button(tr("player.room.leave"), role: .destructive) {
                Haptics.play(.warning)
                play.close()
            }
            if session?.room?.isHost == true {
                Button(tr("player.room.end"), role: .destructive) { endAndClose() }
            }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(tr(leavesOthersBehind ? "player.exit.hostHint" : "player.exit.stayHint"))
        }
    }

    private var leavesOthersBehind: Bool {
        guard let room = session?.room else { return false }
        return room.isHost && room.connectedPlayers > 1
    }

    private func endAndClose() {
        guard let session else { return }
        Haptics.play(.warning)
        Task {
            // A room that is gone already is as good as ended.
            try? await session.perform(.end)
            if play.session?.id == session.id { play.close() }
        }
    }
}
