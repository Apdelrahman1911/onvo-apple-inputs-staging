import SwiftUI
import OnvoPlay

/// The running game above the whole app. The shell places it once, on top of the tab view
/// and outside everything that is rebuilt with the language or the account.
///
/// While the game is minimized the overlay stays in the window, invisible and without
/// touches: WebKit stops pages that are not in one, and a host's page runs the room's world.
struct PlayerOverlay: View {
    @Environment(PlayCenter.self) private var play
    @Environment(AppRouter.self) private var router
    @Environment(\.playerOrigins) private var origins
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Stays until the closing animation is over, longer than the session of `PlayCenter`.
    @State private var ui: PlayerUI?
    /// 0 is full screen, 1 is on the cover or the bar.
    @State private var progress: CGFloat = 1
    @State private var drag: CGFloat = 0
    @State private var target = CGRect.zero
    @State private var isParked = true
    @State private var isLeaving = false
    /// The stage was drawn small once. Without that there is nothing to grow from.
    @State private var hasAppeared = false

    var body: some View {
        GeometryReader { proxy in
            let safe = proxy.safeAreaInsets
            let screen = CGSize(width: proxy.size.width + safe.leading + safe.trailing,
                                height: proxy.size.height + safe.top + safe.bottom)
            let bar = origins.barCover(on: screen, bottomInset: safe.bottom, rightToLeft: direction == .rightToLeft)
            ZStack(alignment: .topLeading) {
                if let ui {
                    Color.black
                        .opacity(isParked ? 0 : 1 - Double(shown))
                        .allowsHitTesting(!isParked)
                    stage(ui, screen: screen, bar: bar, insets: insets(proxy))
                        .onAppear(perform: appeared)
                        .id(ui.session.id)
                }
            }
            .frame(width: screen.width, height: screen.height, alignment: .topLeading)
            .offset(x: -safe.leading, y: -safe.top)
            .onChange(of: play.session?.id, initial: true) { sessionChanged(screen) }
            .onChange(of: play.stage) { old, new in stageChanged(from: old, to: new, screen: screen, bar: bar) }
        }
        // The keyboard belongs to the sheet. It never resizes the game.
        .ignoresSafeArea(.keyboard)
        // Frames here are physical. What is inside gets the direction of the language back.
        .environment(\.layoutDirection, .leftToRight)
        .modifier(PlayerSystemChrome(isPlaying: play.stage == .fullScreen))
        .modifier(RoomBlocks(session: play.session))
        .background { if let ui { PlayerSheetHost(ui: ui) } }
        .modifier(CloseGameDialog(session: ui?.session, isPresented: Binding(
            get: { ui?.isAskingToClose == true }, set: { ui?.isAskingToClose = $0 })))
        // Beside the overlay and not in it, because this one makes room for the keyboard.
        .overlay { if let ui, play.stage == .fullScreen { PlayerSidePanel(ui: ui) } }
        .environment(\.playerLinks, ui.map { PlayerLinks(router: router, play: play, session: $0.session) })
    }

    private var shown: CGFloat { max(progress, drag) }

    /// Physical, like everything here: the reader itself runs from left to right.
    private func insets(_ proxy: GeometryProxy) -> PlayerGeometry.Insets {
        let safe = proxy.safeAreaInsets
        var insets = PlayerGeometry.Insets(top: safe.top, left: safe.leading, bottom: safe.bottom, right: safe.trailing)
        #if compiler(>=6.2)
        // A window on iPad has buttons of its own in a corner, outside of the safe area.
        if #available(iOS 26.0, *) {
            let corners = proxy.containerCornerInsets
            insets.leftButtons = Self.reach(corners.topLeading, side: safe.leading, top: safe.top)
            insets.rightButtons = Self.reach(corners.topTrailing, side: safe.trailing, top: safe.top)
        }
        #endif
        return insets
    }

    /// The reader starts at the safe area, so the overlap it reports does too.
    private static func reach(_ overlap: CGSize, side: CGFloat, top: CGFloat) -> CGSize {
        guard overlap.width > 0, overlap.height > 0 else { return .zero }
        return CGSize(width: overlap.width + side, height: overlap.height + top)
    }

    private func stage(_ ui: PlayerUI, screen: CGSize, bar: CGRect, insets: PlayerGeometry.Insets) -> some View {
        PlayerStageView(
            ui: ui,
            geometry: PlayerGeometry(size: screen, safeArea: insets, layout: ui.layout),
            controlsOpacity: 1 - Double(min(1, shown * 5)),
            onDrag: { dragged($0, screen: screen, bar: bar) },
            onDragEnd: { translation, predicted in dragEnded(translation, predicted) })
            .environment(\.layoutDirection, direction)
            .overlay {
                // The game turns into the cover it came from.
                RemoteImage(ui.game.cover)
                    .opacity(Double(max(0, shown - 0.5) * 2))
                    .allowsHitTesting(false)
            }
            .modifier(PlayerMorphEffect(progress: reduceMotion ? 0 : shown, screen: screen, target: target,
                                        targetRadius: OnvoRadius.lg))
            .opacity(opacity)
            .allowsHitTesting(play.stage == .fullScreen && !isLeaving)
            .accessibilityHidden(play.stage != .fullScreen)
            .accessibilityAction(.escape) { play.minimize() }
    }

    private var opacity: Double {
        if isParked { return 0 }
        if reduceMotion { return 1 - Double(shown) }
        // Fades on the last stretch, where the real cover takes over.
        return shown > 0.85 ? Double((1 - shown) / 0.15) : 1
    }

    // MARK: Moving

    private func sessionChanged(_ screen: CGSize) {
        guard let session = play.session else { return }
        guard ui?.session.id != session.id else { return }
        ui?.stop()
        ui = PlayerUI(session: session)
        isLeaving = false
        drag = 0
        hasAppeared = false
        isParked = true
        progress = 1
        aim(at: origins.cover(of: session.game.id, on: screen), screen: screen)
    }

    private func appeared() {
        hasAppeared = true
        if play.stage == .fullScreen { open() }
    }

    private func stageChanged(from old: PlayCenter.Stage, to new: PlayCenter.Stage, screen: CGSize, bar: CGRect) {
        guard let ui else { return }
        switch new {
        case .fullScreen:
            // A new game opens by itself, see `appeared`.
            guard hasAppeared, isParked || progress > 0 else { return }
            aim(at: old == .minimized ? bar : origins.cover(of: ui.game.id, on: screen), screen: screen)
            open()
        case .minimized:
            aim(at: bar, screen: screen)
            close {}
        case .none:
            isLeaving = true
            if old == .minimized {
                remove(ui)
            } else {
                aim(at: origins.cover(of: ui.game.id, on: screen), screen: screen)
                close { remove(ui) }
            }
        }
    }

    private func open() {
        isParked = false
        ui?.wakeControls()
        withOnvoAnimation { progress = 0 }
    }

    private func close(then finish: @escaping () -> Void) {
        // The drag hands its position over, so the picture does not jump back first.
        progress = shown
        drag = 0
        withAnimation(reduceMotion ? OnvoMotion.fade : OnvoMotion.layout) {
            progress = 1
        } completion: {
            // Somebody may have opened it again in the meantime.
            if play.stage != .fullScreen { isParked = true }
            finish()
        }
    }

    private func remove(_ closed: PlayerUI) {
        guard ui === closed, play.session?.id != closed.session.id else { return }
        closed.stop()
        ui = nil
        isParked = true
        progress = 1
    }

    /// Without a cover on the screen the player rises from, and sinks to, the lower middle.
    private func aim(at frame: CGRect?, screen: CGSize) {
        let side = screen.width * 0.5
        target = frame ?? CGRect(x: (screen.width - side) / 2, y: screen.height * 0.72, width: side, height: side)
    }

    // MARK: Dragging

    private func dragged(_ translation: CGFloat, screen: CGSize, bar: CGRect) {
        if drag == 0 { aim(at: bar, screen: screen) }
        drag = DismissDrag.progress(for: translation, height: screen.height)
    }

    private func dragEnded(_ translation: CGFloat, _ predicted: CGFloat) {
        if DismissDrag.minimizes(translation: translation, predicted: predicted) {
            Haptics.play(.tap)
            play.minimize()
        } else {
            withOnvoAnimation(OnvoMotion.control) { drag = 0 }
        }
    }
}

private extension PlayerUI {
    var layout: PlayGame.Layout { PlayGame.Layout(rawValue: game.player.layout.rawValue) ?? .immersive }
}

/// Tells the room which accounts are blocked, also when somebody is blocked while it runs.
private struct RoomBlocks: ViewModifier {
    let session: PlaySession?
    @Environment(AppModel.self) private var app

    private struct State: Equatable {
        let session: UUID?
        let accounts: Set<String>
    }

    func body(content: Content) -> some View {
        let state = State(session: session?.id, accounts: app.session.people.blocked)
        content
            .onChange(of: state, initial: true) { session?.blockedAccounts = $1.accounts }
            .task(id: session?.room?.id) {
                guard session?.room != nil, app.isMember else { return }
                await app.session.people.loadBlocked()
            }
    }
}

/// Nothing of the system stays on the screen while playing, and swipes from the edges go
/// to the game first.
private struct PlayerSystemChrome: ViewModifier {
    let isPlaying: Bool

    func body(content: Content) -> some View {
        content
            .statusBarHidden(isPlaying)
            .persistentSystemOverlays(isPlaying ? .hidden : .automatic)
            .defersSystemGestures(on: isPlaying ? .all : [])
    }
}
