import SwiftUI
import OnvoPlay

/// What the sheet or the side panel shows.
struct PlayerPanelView: View {
    let ui: PlayerUI
    let panel: PlayerPanel
    var onClose: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        content
            .background {
                // Escape on a hardware keyboard, also while a text field is active.
                Button("", action: close)
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
            .sheet(item: Binding { base == panel ? nil : page } set: { if $0 == nil, session.panel == panel { ui.goBack() } }) {
                switch $0 {
                case .person(let person): PersonSheet(page: person)
                case .invite: inviting
                }
            }
    }

    private var session: PlaySession { ui.session }

    /// What opens over this one: a person, or the way to invite somebody.
    private enum Page: Identifiable {
        case person(PersonPage), invite

        var id: String {
            switch self {
            case .person(let page): page.id
            case .invite: "invite"
            }
        }
    }

    private var page: Page? {
        guard !ui.isUnseen else { return nil }
        switch panel {
        case .profile(let seat): return session.people[seat].map { .person(PersonPage(seat: seat, person: $0, isChat: false)) }
        case .message(let seat): return session.people[seat].map { .person(PersonPage(seat: seat, person: $0, isChat: true)) }
        case .invite: return .invite
        default: return nil
        }
    }

    private var inviting: some View {
        GameShareSheet(game: ui.game, room: ui.room.map { GameShareRoom(id: $0.id, name: $0.name) })
    }

    /// What lies below that page: where it was opened, or nothing when the game itself asked for it.
    /// Beside the game there is no sheet yet, so there the room lies below.
    private var base: PlayerPanel {
        guard page != nil else { return panel }
        return ui.back ?? (onClose == nil ? panel : .room)
    }

    @ViewBuilder
    private var content: some View {
        switch base {
        case .room, .chat, .settings: PlayerTabs(ui: ui, tab: base, onClose: close)
        case .profile(let seat), .message(let seat):
            if case .person(let page) = page { PersonSheet(page: page) } else { SeatCard(ui: ui, seat: seat, onClose: close).id(seat) }
        case .invite: inviting
        case .plus: PlusVoiceSheet(ui: ui, onClose: close)
        }
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }
}

/// Somebody in the room as the whole app knows them.
private struct PersonPage: Identifiable {
    let seat: String
    let person: RoomPerson
    let isChat: Bool

    var id: String { "\(seat)/\(isChat)" }
}

/// The real page of the app, and not a copy of it. The game goes on behind.
private struct PersonSheet: View {
    let page: PersonPage

    var body: some View {
        let author = page.person.author
        PageSheet {
            if page.isChat {
                DirectChatView(peer: ChatPeer(handle: author.username, author: author))
            } else {
                ProfileView(target: ProfileTarget(handle: author.username, author: author))
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

/// Room, chat and settings under one header.
private struct PlayerTabs: View {
    let ui: PlayerUI
    let tab: PlayerPanel
    let onClose: () -> Void

    @Environment(\.verticalSizeClass) private var height

    private var session: PlaySession { ui.session }
    /// On a phone in landscape the keyboard leaves room for the text and little else.
    private var showsHeader: Bool { !(ui.isWriting && height == .compact) }

    var body: some View {
        VStack(spacing: 0) {
            if showsHeader { header }
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .commandError(ui.control)
        }
        .background(alignment: .top) { if height != .compact { art } }
    }

    private var header: some View {
        VStack(spacing: 0) {
            SheetHeader(ui.title, subtitle: subtitle, onClose: onClose) {
                PlayerThumbnail(game: ui.game, title: ui.title, size: 44)
            } trailing: {}
            if ui.isOnline {
                Picker(ui.title, selection: Binding(get: { tab }, set: { session.panel = $0 })) {
                    Text(verbatim: title("player.tab.room", ui.room?.requests.count ?? 0)).tag(PlayerPanel.room)
                    Text(verbatim: title("player.tab.chat", tab == .chat ? 0 : session.chat.unread)).tag(PlayerPanel.chat)
                    Text(tr("player.tab.settings")).tag(PlayerPanel.settings)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, OnvoSpacing.xs)
                .padding(.bottom, OnvoSpacing.md)
            }
        }
    }

    /// The system's tabs have no badge, so the number stands behind the name.
    private func title(_ key: String, _ count: Int) -> String { count > 0 ? "\(tr(key)) · \(OnvoFormat.compact(count))" : tr(key) }

    /// The colors of the game fall onto the sheet, so that it belongs to this game.
    private var art: some View {
        CoverBackdrop(ui.backdrop, title: ui.title)
            .frame(height: 170)
            .mask { LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom) }
            .ignoresSafeArea(edges: .top)
    }

    @ViewBuilder
    private var page: some View {
        switch tab {
        case .chat: RoomChatView(ui: ui)
        case .settings: GameSettingsView(ui: ui)
        default: RoomTab(ui: ui)
        }
    }

    private var subtitle: String? {
        guard ui.isOnline else { return nil }
        switch ui.room?.status {
        case nil: return PlayerText.line(tr("player.presence.solo"), ui.activity)
        case .reconnecting: return tr("player.presence.reconnecting")
        default: return tr("player.presence.connected")
        }
    }
}

/// A page of the sheet that scrolls, with even space between its cards.
struct PanelPage<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl, content: content)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, OnvoSpacing.sm)
                .padding(.bottom, OnvoSpacing.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
