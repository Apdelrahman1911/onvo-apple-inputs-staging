import SwiftUI
import OnvoPlay

/// How the game looks, sounds and answers on this device, and the ways out of it.
struct GameSettingsView: View {
    let ui: PlayerUI
    @State private var asksToReset = false
    @State private var report: PlayerReport?
    @State private var givesFeedback = false
    @Environment(\.playerLinks) private var links

    var body: some View {
        @Bindable var ui = ui
        @Bindable var session = ui.session
        PanelPage {
            GroupedSection(isRaised: true) {
                ToggleRow(tr("player.settings.sound"), icon: session.settings.sound ? .speaker : .speakerOff,
                          isOn: $session.settings.sound)
                if ui.isOnline {
                    ToggleRow(tr("player.settings.chatOverGame"), icon: .chat, isOn: $ui.showsFloatingChat)
                }
                ActionRow(tr(ui.isCollapsed ? "player.settings.expand" : "player.settings.collapse"),
                          icon: ui.isCollapsed ? .expand : .minimize) {
                    ui.isCollapsed.toggle()
                    session.panel = nil
                }
            }
            if !options.isEmpty {
                GroupedSection(tr("player.settings.graphics"), isRaised: true) {
                    ForEach(options, id: \.self) { GraphicsRow(session: session, option: $0) }
                }
            }
            if session.hasLook {
                GroupedSection(tr("player.settings.camera"), isRaised: true) {
                    ToggleRow(tr("player.settings.invertX"), isOn: inverted($session.settings.lookX))
                    ToggleRow(tr("player.settings.invertY"), isOn: inverted($session.settings.lookY))
                }
            }
            GroupedSection(isRaised: true) {
                ActionRow(tr("player.load.reload"), icon: .refresh) {
                    session.panel = nil
                    session.reload()
                }
                // A private link has no page in the Store. The service takes a report about its maker.
                if session.game.isLink, !session.isPreview {
                    ActionRow(tr("games.report.creator"), icon: .flag) { report = .player(id: session.game.creatorProfile.id) }
                }
                if !session.game.isLink, !session.isPreview, !isMine {
                    ActionRow(tr("feedback.title"), icon: .compose, accessory: .chevron) {
                        if session.hasAccount { givesFeedback = true } else { links?.signIn() }
                    }
                }
                if !session.game.isLink, !session.isPreview {
                    ActionRow(tr("player.settings.gamePage"), icon: .games, accessory: .chevron) { links?.openGame() }
                    ActionRow(tr("player.settings.reportGame"), icon: .flag) { report = .game(id: session.game.id) }
                }
                if ui.room == nil, session.hasSoloSave {
                    ActionRow(tr("player.settings.reset"), icon: .trash, isDestructive: true) { asksToReset = true }
                }
            }
        }
        .confirmationDialog(tr("player.settings.resetAsk"), isPresented: $asksToReset, titleVisibility: .visible) {
            Button(tr("player.settings.resetConfirm"), role: .destructive) {
                Haptics.play(.warning)
                session.panel = nil
                session.resetSoloSave()
            }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(tr("player.settings.resetBody"))
        }
        .playerReport($report, session: session)
        .sheet(isPresented: $givesFeedback) { FeedbackSheet(game: ui.game) }
    }

    private var isMine: Bool { ui.session.me?.id == ui.game.creatorProfile.id }

    private var options: [GraphicsOption] { GraphicsOption.offered(ui.session.graphicsOptions) }

    /// Games only learn the direction, 1 or -1.
    private func inverted(_ axis: Binding<Double>) -> Binding<Bool> {
        Binding(get: { axis.wrappedValue < 0 }, set: { axis.wrappedValue = $0 ? -1 : 1 })
    }
}

/// One quality choice of the game: a switch, or a menu with its levels.
private struct GraphicsRow: View {
    @Bindable var session: PlaySession
    let option: GraphicsOption

    var body: some View {
        let title = tr("player.settings.\(option.rawValue)")
        let value = option.value(in: session.settings)
        if case .flag(let isOn) = value {
            ToggleRow(title, isOn: Binding(get: { isOn }, set: { session.settings.graphics[option.rawValue] = .flag($0) }))
        } else {
            OnvoRow(title) {
                Picker(title, selection: Binding(get: { value }, set: { session.settings.graphics[option.rawValue] = $0 })) {
                    ForEach(option.values, id: \.self) { choice in
                        if case .choice(let name) = choice { Text(tr("player.settings.\(name)")).tag(choice) }
                    }
                }
                .labelsHidden()
            }
        }
    }
}
