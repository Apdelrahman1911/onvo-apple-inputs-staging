import SwiftUI

/// One icon inside a group of controls. The group is the glass, so the button has none.
struct ControlButton: View {
    private let icon: OnvoIcon
    private let label: String
    private let isOn: Bool
    private let action: () -> Void

    init(_ icon: OnvoIcon, label: String, isOn: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.isOn = isOn
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Icon(icon, filled: isOn, size: 21)
                .foregroundStyle(.white)
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.88))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(label, onvo: icon) }
    }
}

extension View {
    /// The glass under a group of controls. Games place their interface around a fixed
    /// height, so the controls do not grow with the text size.
    func controlCapsule() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(height: PlayerGeometry.barHeight)
            // On the controls themselves and never in a `GlassContainer`: that draws all its glass above
            // everything else in it, so glass in a background would cover the icons.
            .glass(.clear, in: Capsule(), interactive: true)
            // Clear glass over a white game is white, and so are the icons. This stays when they fade.
            .background { Capsule().fill(.black.opacity(0.45)) }
            .contentShape(Capsule())
    }
}

/// The cover of the game as a small square.
struct PlayerThumbnail: View {
    let game: Game
    let title: String
    var size: CGFloat = 34

    var body: some View {
        CoverImage(game.cover, title: title, ratio: .square, radius: size * 0.28)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Everything that ends or hides the game, for a long press on the way back.
struct PlayerMenu: View {
    let ui: PlayerUI
    @Environment(PlayCenter.self) private var play

    var body: some View {
        Button { play.minimize() } label: { Label(tr("player.bar.minimize"), onvo: .chevronDown) }
        Button { ui.isCollapsed.toggle() } label: {
            Label(tr(ui.isCollapsed ? "player.bar.expand" : "player.bar.collapse"), onvo: ui.isCollapsed ? .expand : .minimize)
        }
        if ui.room != nil {
            Button { ui.session.leaveRoom() } label: { Label(tr("player.room.leave"), onvo: .door) }
        }
        DangerButton(tr("player.bar.close"), onvo: .close) { ui.close(play) }
    }
}
