import SwiftUI

private struct ReportRoomKey: EnvironmentKey {
    static let defaultValue: ((RoomItem) -> Void)? = nil
}

extension EnvironmentValues {
    /// Opens the report form. Nil where nobody put `roomReports()` around the cards.
    var reportRoom: ((RoomItem) -> Void)? {
        get { self[ReportRoomKey.self] }
        set { self[ReportRoomKey.self] = newValue }
    }
}

extension View {
    /// Holds the report form for the room cards inside. It is not on the card, because a
    /// room can close while somebody still writes about it.
    func roomReports() -> some View { modifier(RoomReports()) }

    /// What a long press on a room offers.
    func roomMenu(_ item: RoomItem) -> some View { modifier(RoomMenu(item: item)) }

    /// The same as actions, for a card that is one element for VoiceOver.
    func roomVoiceMenu(_ item: RoomItem) -> some View { modifier(RoomVoiceMenu(item: item)) }
}

private struct RoomVoiceMenu: ViewModifier {
    let item: RoomItem
    @Environment(\.reportRoom) private var report

    func body(content: Content) -> some View {
        content.accessibilityActions { RoomMenuItems(item: item, report: report) }
    }
}

private struct RoomReports: ViewModifier {
    @State private var item: RoomItem?
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        content
            .environment(\.reportRoom) { room in router.asMember(.general) { item = room } }
            .sheet(item: $item) { RoomReportSheet(game: $0.game, room: $0.id, name: $0.room.name) }
    }
}

private struct RoomMenu: ViewModifier {
    let item: RoomItem
    @Environment(\.reportRoom) private var report
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.contextMenu {
            RoomMenuItems(item: item, report: report).environment(model)
        } preview: {
            CoverImage(item.game.cover, title: item.game.title).frame(width: 300)
        }
    }
}

struct RoomMenuItems: View {
    let item: RoomItem
    var showsInvite = true
    let report: ((RoomItem) -> Void)?
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.router.open(.game(GameTarget(item.game))) } label: {
            Label(tr("rooms.gameDetails"), onvo: .info)
        }
        if showsInvite, model.isMember, !item.game.isLink {
            Button { model.router.present(.shareGame(item.game, room: GameShareRoom(id: item.id, name: item.room.name))) } label: {
                Label(tr("invite.title.room"), onvo: .personPlus)
            }
        }
        Button { RoomWords.copyLink(game: item.game.id, room: item.id) } label: {
            Label(tr("share.copyLink"), onvo: .link)
        }
        if let report, !item.game.isLink {
            DangerButton(tr("games.report.room"), onvo: .flag) { report(item) }
        }
    }
}
