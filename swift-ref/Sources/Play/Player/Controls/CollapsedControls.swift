import SwiftUI

/// The controls as one round button. It can be thrown into any corner and stays there,
/// also in the next game. The microphone keeps a button of its own while voice is on.
struct CollapsedControls: View {
    let ui: PlayerUI
    let geometry: PlayerGeometry
    let isQuiet: Bool
    @State private var translation = CGSize.zero
    @State private var isDragging = false
    /// The system can take a touch away without a word. This falls back by itself then.
    @GestureState private var isTouching = false

    var body: some View {
        let center = geometry.center(of: ui.corner)
        // The second button stands on the inner side of the first.
        let side: CGFloat = ui.corner.isLeft ? 1 : -1
        ZStack {
            if ui.room?.isAudible == true {
                MicButton(state: ui.micState, voice: ui.session.voice, action: ui.tapMic)
                    .controlCapsule()
                    .physicalPosition(x: center.x + side * (PlayerGeometry.smallControl + 8), y: center.y)
            }
            cover
                // Before the button, or letting go would also open the controls.
                .highPriorityGesture(throwing(from: center))
                .onChange(of: isTouching) {
                    guard !$1, isDragging else { return }
                    isDragging = false
                    move(to: ui.corner)
                }
                .physicalPosition(x: center.x + translation.width, y: center.y + translation.height)
        }
    }

    private var cover: some View {
        let requests = ui.room?.requests.count ?? 0
        return Button { ui.isCollapsed = false } label: {
            CoverImage(ui.game.cover, title: ui.title, ratio: .square, radius: 20)
                .frame(width: 40, height: 40)
                .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1.5))
                .opacity(isQuiet && !isDragging ? 0.55 : 1)
                .overlay(alignment: .topTrailing) {
                    if requests > 0 {
                        CountBadge(requests).padding(.top, -4).padding(.trailing, -6)
                    } else if ui.session.chat.unread > 0 {
                        UnreadDot()
                    }
                }
                .frame(width: PlayerGeometry.smallControl, height: PlayerGeometry.smallControl)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                .scaleEffect(isDragging ? 1.12 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.92))
        .accessibilityLabel(tr("player.bar.expand"))
        .accessibilityValue(requests > 0 ? tr("player.a11y.requests", ["count": requests])
                            : ui.session.chat.unread > 0 ? tr("player.a11y.unread") : "")
        .accessibilityAction(named: tr("player.a11y.moveControls")) { move(to: ui.corner.opposite) }
        .contextMenu { PlayerMenu(ui: ui) }
    }

    private func throwing(from center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($isTouching) { _, state, _ in state = true }
            .onChanged { value in
                isDragging = true
                translation = value.translation
                ui.wakeControls()
            }
            .onEnded { value in
                isDragging = false
                move(to: geometry.corner(near: CGPoint(x: center.x + value.predictedEndTranslation.width,
                                                       y: center.y + value.predictedEndTranslation.height)))
            }
    }

    private func move(to corner: PlayerCorner) {
        if corner != ui.corner { Haptics.play(.select) }
        withOnvoAnimation(OnvoMotion.control) {
            ui.corner = corner
            translation = .zero
        }
    }
}
