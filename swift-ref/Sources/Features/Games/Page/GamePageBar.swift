import SwiftUI

/// Save, share and the rest, over the art.
struct GamePageBar: ToolbarContent {
    let model: GamePageModel
    let isGone: Bool
    /// Asks first.
    let block: () -> Void
    @Environment(AppModel.self) private var app
    private var taps = GameTaps()

    init(model: GamePageModel, isGone: Bool, block: @escaping () -> Void) {
        self.model = model
        self.isGone = isGone
        self.block = block
    }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if let game = model.game, !isGone { buttons(game) }
        }
    }

    @ViewBuilder
    private func buttons(_ game: Game) -> some View {
        if !game.isLink {
            let isSaved = taps.isSaved(game)
            Button { taps.toggleSaved(game) } label: { SaveIcon(isSaved: isSaved, size: 22) }
                .tint(isSaved ? OnvoColor.save : OnvoColor.text)
                .accessibilityLabel(tr(isSaved ? "games.unsave" : "games.save"))
                .accessibilityAddTraits(isSaved ? .isSelected : [])
        }
        Button { taps.share(game) } label: { Image(onvo: .share) }.accessibilityLabel(tr("games.share")).tint(OnvoColor.text)
        if !model.isCreator {
            Menu { menu(game) } label: { Image(onvo: .more) }.accessibilityLabel(tr("share.more")).tint(OnvoColor.text)
        }
    }

    @ViewBuilder
    private func menu(_ game: Game) -> some View {
        Button {
            app.router.asMember(.general) { [router = app.router] in router.present(.report(ReportTarget(aboutPageOf: game))) }
        } label: {
            Label(tr(game.isLink ? "games.report.creator" : "games.report.game"), onvo: .flag)
        }
        if !app.isMember {
            // Without an account there is no list of blocked people.
            EmptyView()
        } else if model.isBlocked {
            Button { model.setBlocked(false) } label: {
                Label(tr("postMenu.unblock", ["username": game.creator]), onvo: .ban)
            }
        } else {
            DangerButton(tr("postMenu.block", ["username": game.creator]), onvo: .ban, action: block)
        }
    }
}

extension ReportTarget {
    /// The server takes no reports about private links, so there it is about their maker.
    init(aboutPageOf game: Game) {
        self = game.isLink ? ReportTarget(kind: .user, id: game.creatorProfile.id) : ReportTarget(kind: .game, id: game.id)
    }
}

struct BlockDialog: ViewModifier {
    @Binding var isShown: Bool
    let username: String
    let block: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(tr("confirm.blockTitle", ["username": username]), isPresented: $isShown, titleVisibility: .visible) {
            Button(tr("confirm.block"), role: .destructive) {
                Haptics.play(.warning)
                block()
            }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: {
            Text(tr("confirm.blockBody"))
        }
    }
}
