import SwiftUI

/// The room: the way in, the wait, or the room itself.
struct RoomTab: View {
    let ui: PlayerUI

    var body: some View {
        PanelPage {
            if let room = ui.room {
                RoomLobbyView(ui: ui, room: room)
            } else if ui.session.entry.isBusy {
                WaitingCard(session: ui.session)
            } else {
                RoomEntryView(ui: ui)
            }
        }
        .refreshes { await refresh() }
        .bottomActionBar(isVisible: showsCreate) {
            CreateRoomBar(entry: ui.entry, onAlone: offersAlone ? { ui.session.panel = nil } : nil)
        }
    }

    private var offersAlone: Bool { ui.session.isRoomOffered && !ui.session.game.needsOthers }

    private var showsCreate: Bool {
        ui.room == nil && !ui.session.entry.isBusy && ui.entry.invite == nil && ui.session.hasAccount
    }

    private func refresh() async {
        if ui.room == nil { await ui.entry.refreshRooms() }
    }
}
