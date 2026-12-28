import SwiftUI
import OnvoPlay

/// The game with everything that lies on it, at the size of the screen.
struct PlayerStageView: View {
    let ui: PlayerUI
    let geometry: PlayerGeometry
    /// The controls disappear before the picture shrinks.
    let controlsOpacity: Double
    let onDrag: (CGFloat) -> Void
    let onDragEnd: (_ translation: CGFloat, _ predicted: CGFloat) -> Void

    private var session: PlaySession { ui.session }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            game
            switch session.phase {
            case .preparing(let progress):
                PlayerLaunchView(ui: ui, safeArea: geometry.safeArea, progress: progress).transition(.opacity)
            case .failed(let failure):
                PlayerFailureView(ui: ui, safeArea: geometry.safeArea, failure: failure).transition(.opacity)
            case .running:
                if let ending = session.ending, ending.isOver {
                    RoomOverView(ui: ui, safeArea: geometry.safeArea, ending: ending).transition(.opacity)
                } else {
                    controls.transition(.opacity)
                }
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
        .onvoAnimation(value: session.phase)
        .onvoAnimation(value: session.ending)
        .background { PlayerAnnouncer(ui: ui) }
        .onChange(of: geometry.viewport(collapsed: ui.isCollapsed), initial: true) { session.setViewport($1) }
        .onChange(of: ui.room?.id) { ui.roomChanged() }
        .onChange(of: ui.game.id) { ui.gameChanged() }
        .onChange(of: session.panel) { ui.panelChanged(from: $0, to: $1) }
        .onChange(of: session.voice.link) { if $1 == .connected { ui.voiceConnected() } }
        .onChange(of: geometry.usesSidePanel, initial: true) { ui.usesSidePanel = $1 }
        // The player looks the same in both themes.
        .environment(\.colorScheme, .dark)
        .tint(OnvoColor.text)
    }

    @ViewBuilder
    private var game: some View {
        if let host = session.host {
            let frame = geometry.game
            GameHostView(host: host)
                .frame(width: frame.width, height: frame.height)
                .physicalPosition(x: frame.midX, y: frame.midY)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(tr("player.a11y.game", ["game": ui.title]))
                .accessibilitySortPriority(-1)
        }
    }

    private var controls: some View {
        ZStack(alignment: .topLeading) {
            if ui.isOnline, ui.showsFloatingChat, session.panel == nil {
                FloatingChat(ui: ui, geometry: geometry)
            }
            PlayerControls(ui: ui, geometry: geometry, onDrag: onDrag, onDragEnd: onDragEnd)
            PlayerBannerView(ui: ui)
                .frame(maxWidth: min(410, geometry.size.width * 0.86))
                .frame(maxWidth: .infinity)
                .padding(.top, geometry.rail)
        }
        .opacity(controlsOpacity)
        .onAppear {
            ui.wakeControls()
            ui.hintOrientation(isLandscape: geometry.size.width > geometry.size.height)
        }
    }
}

extension View {
    /// `position` with coordinates that are never mirrored. The content keeps the
    /// direction of the language.
    func physicalPosition(x: CGFloat, y: CGFloat) -> some View {
        modifier(PhysicalPosition(point: CGPoint(x: x, y: y)))
    }
}

private struct PhysicalPosition: ViewModifier {
    let point: CGPoint
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        content
            .environment(\.layoutDirection, direction)
            .position(point)
            .environment(\.layoutDirection, .leftToRight)
    }
}
