import SwiftUI
import OnvoPlay

/// The two groups of controls over the game, or the one round button they fold into.
/// Everything between them belongs to the game.
struct PlayerControls: View {
    let ui: PlayerUI
    let geometry: PlayerGeometry
    let onDrag: (CGFloat) -> Void
    let onDragEnd: (_ translation: CGFloat, _ predicted: CGFloat) -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.colorSchemeContrast) private var contrast
    /// The system can take a touch away without a word. This falls back by itself then.
    @GestureState private var isTouching = false
    @State private var isPulling = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            shade
            if ui.isCollapsed {
                CollapsedControls(ui: ui, geometry: geometry, isQuiet: isQuiet)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else {
                bar.transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .onvoAnimation(OnvoMotion.control, value: ui.isCollapsed)
        .onvoAnimation(OnvoMotion.fade, value: isQuiet)
        .simultaneousGesture(TapGesture().onEnded { ui.wakeControls() })
    }

    private var bar: some View {
        let frame = geometry.bar
        return HStack(spacing: 6) {
            GameGroup(ui: ui, isWide: isWide, isQuiet: isQuiet)
            Spacer(minLength: isWide ? 48 : 0)
            if ui.isOnline { PeopleGroup(ui: ui, isQuiet: isQuiet) }
        }
        .simultaneousGesture(pull)
        .onChange(of: isTouching) {
            guard !$1, isPulling else { return }
            isPulling = false
            onDragEnd(0, 0)
        }
        .frame(width: frame.width, height: frame.height)
        .physicalPosition(x: frame.midX, y: frame.midY)
    }

    private var isWide: Bool { geometry.size.width >= 700 }

    /// Down puts the whole player away, a flick up folds the controls.
    private var pull: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($isTouching) { _, state, _ in state = true }
            .onChanged { value in
                isPulling = true
                ui.wakeControls()
                onDrag(value.translation.height)
            }
            .onEnded { value in
                isPulling = false
                if value.translation.height < -20 {
                    onDragEnd(0, 0)
                    Haptics.play(.tap)
                    ui.isCollapsed = true
                } else {
                    onDragEnd(value.translation.height, value.predictedEndTranslation.height)
                }
            }
    }

    /// Above the 35% of the design: less than this disappears in a white game.
    static let quiet = 0.6

    /// Assistive technologies need the controls to stay where and how they are.
    private var isQuiet: Bool {
        ui.isFaded && ui.session.panel == nil && !voiceOver && !switchControl && contrast != .increased
    }

    /// Keeps white icons readable over a bright sky.
    private var shade: some View {
        LinearGradient(colors: [.black.opacity(0.34), .black.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: geometry.rail + 24)
            .opacity(ui.isCollapsed || isQuiet ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Back to the app, and the game itself.
private struct GameGroup: View {
    let ui: PlayerUI
    let isWide: Bool
    let isQuiet: Bool
    @Environment(PlayCenter.self) private var play

    var body: some View {
        HStack(spacing: 0) {
            ControlButton(.chevronDown, label: tr("player.bar.minimize")) { play.minimize() }
            // The room first: that is what most people look for. The settings are one tab further.
            Button { ui.toggle(ui.isOnline ? .room : .settings) } label: {
                HStack(spacing: 8) {
                    PlayerThumbnail(game: ui.game, title: ui.title, size: 34)
                    if isWide {
                        Text(verbatim: ui.title)
                            .onvoLabelFont(.label)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                }
                .padding(.trailing, isWide ? 14 : 6)
                .frame(minHeight: OnvoSize.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(tr(ui.isOnline ? "player.bar.people" : "player.bar.settings"))
        }
        .opacity(isQuiet ? PlayerControls.quiet : 1)
        .controlCapsule()
        .contextMenu { PlayerMenu(ui: ui) }
    }
}

/// People, chat, microphone and the invitation.
private struct PeopleGroup: View {
    let ui: PlayerUI
    let isQuiet: Bool

    var body: some View {
        HStack(spacing: 0) {
            people
            chat
            MicButton(state: ui.micState, voice: ui.session.voice, action: ui.tapMic)
                .opacity(isQuiet && ui.micState != .live ? PlayerControls.quiet : 1)
            invite
        }
        .controlCapsule()
        .fixedSize()
    }

    private var requests: Int { ui.room?.requests.count ?? 0 }
    private var count: Int { ui.room?.connectedPlayers ?? 1 }

    private var people: some View {
        Button { ui.toggle(.room) } label: {
            HStack(spacing: 5) {
                Icon(.people, filled: ui.session.panel == .room, size: 20)
                Text(verbatim: "\(count)")
                    .onvoLabelFont(.label)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(count)))
                    .onvoAnimation(OnvoMotion.control, value: count)
            }
            .foregroundStyle(.white)
            .opacity(isQuiet ? PlayerControls.quiet : 1)
            .overlay(alignment: .topTrailing) { CountBadge(requests).padding(.top, -11).padding(.trailing, -9) }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .frame(minHeight: OnvoSize.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .fixedSize()
        .accessibilityLabel(tr("player.bar.people"))
        .accessibilityValue(PlayerText.line(tr("player.a11y.people", ["count": count]),
                                            requests > 0 ? tr("player.a11y.requests", ["count": requests]) : nil))
    }

    private var chat: some View {
        ControlButton(.chat, label: tr("player.bar.chat"), isOn: ui.session.panel == .chat) { ui.toggle(.chat) }
            .opacity(isQuiet ? PlayerControls.quiet : 1)
            .overlay(alignment: .topTrailing) {
                if ui.session.chat.unread > 0 {
                    UnreadDot().padding(9).transition(.scale.combined(with: .opacity))
                }
            }
            .onvoAnimation(OnvoMotion.pop, value: ui.session.chat.unread > 0)
            .accessibilityValue(ui.session.chat.unread > 0 ? tr("player.a11y.unread") : "")
    }

    private var invite: some View {
        Button { ui.invite() } label: {
            Icon(.plus, size: 21)
                .foregroundStyle(OnvoColor.onAction)
                .frame(width: 38, height: 38)
                .background(OnvoColor.action, in: Circle())
                .opacity(isQuiet ? PlayerControls.quiet : 1)
                .padding(.trailing, 4)
                .padding(.leading, 2)
                .frame(minHeight: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
        .accessibilityLabel(tr("player.bar.inviteFriends"))
    }
}

struct UnreadDot: View {
    var body: some View {
        Circle()
            .fill(OnvoColor.lemon)
            .frame(width: 9, height: 9)
            .overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 1.5).padding(-1.5))
            // It lies on a button and must not take its touches.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
