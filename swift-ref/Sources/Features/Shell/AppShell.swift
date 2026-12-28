import SwiftUI

/// The app once somebody is in it, as a member or a guest: five tabs, the sheets that
/// open from anywhere, and above everything the running game.
struct AppShell: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(PlayCenter.self) private var play

    var body: some View {
        @Bindable var router = router
        ZStack {
            VStack(spacing: 0) {
                // Above the tabs, not over them, so it can not cover a navigation bar.
                LoginEndedCard()
                VerifyEmailBanner()
                MainTabs()
            }
            .accessibilityHidden(play.stage == .fullScreen)
            PlayerOverlay()
        }
        .roomOpenBanner()
        .giftArrivals()
        .sheet(item: sheet(covers: false), onDismiss: router.sheetClosed) { SheetContent(sheet: $0) }
        .fullScreenCover(item: sheet(covers: true)) { SheetContent(sheet: $0) }
        .fullScreenCover(item: $router.story) { StoryDeepLinkView(storyId: $0.id) }
        .modifier(ServerMessages())
        .modifier(GameSwitchDialog())
        .environment(\.openURL, OpenURLAction { url in
            // Our own links stay in the app. Everything else leaves it.
            guard let link = AppLink(url, site: OnvoConfig.webBaseURL) else { return .systemAction }
            // A sheet of the router makes room by itself. One of a single screen would stay in front.
            if router.sheet == nil, router.story == nil { LocalSheets.close() }
            router.follow(link)
            return .handled
        })
        .onAppear(perform: connect)
        .onDisappear { router.notReady() }
    }

    /// The router knows one place for sheets. Some of them fill the screen.
    private func sheet(covers: Bool) -> Binding<AppSheet?> {
        Binding { router.sheet.flatMap { $0.fillsScreen == covers ? $0 : nil } } set: { next in
            // A sheet that has gone must not take the next one along.
            if next != nil || router.sheet?.fillsScreen == covers { router.sheet = next }
        }
    }

    private func connect() {
        router.isMember = { [weak model] in model?.isMember ?? false }
        // Also for a game that is minimized already, because its room sheet can be open.
        router.makeRoom = { [weak play] in play?.minimize() }
        router.closeLocalSheets = LocalSheets.close
        router.hasNothing = { [weak model] in
            guard let model else { return false }
            return switch $0 {
            case .inbox: model.inbox.hasNothing
            case .build: ProjectBoard.of(model).hasNothing
            case .home, .games, .you: false
            }
        }
        router.ready()
    }
}

/// Opening a game while the player sits in a room of another one would end that room.
private struct GameSwitchDialog: ViewModifier {
    @Environment(PlayCenter.self) private var play
    @Environment(AppRouter.self) private var router
    @State private var isAsking = false

    func body(content: Content) -> some View {
        content.confirmationDialog(
            tr("shell.switchGame.title", ["game": play.pendingSwitch?.game.title ?? ""]),
            isPresented: Binding(get: { isAsking && play.pendingSwitch != nil }, set: { if !$0 { play.pendingSwitch = nil } }),
            titleVisibility: .visible
        ) {
            Button(tr("shell.switchGame.confirm"), role: .destructive) { play.confirmSwitch() }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: {
            Text(tr("shell.switchGame.message"))
        }
        .task(id: play.pendingSwitch?.id) { await ask() }
    }

    /// The question lies in the app, and nothing opens there while a story or a sheet covers it.
    private func ask() async {
        guard play.pendingSwitch != nil else { return isAsking = false }
        guard !isAsking else { return }
        // What asked for the game is usually closing by itself.
        for _ in 0..<16 where LocalSheets.isOpen { try? await Task.sleep(for: .milliseconds(50)) }
        guard !Task.isCancelled else { return }
        // The router has to know too, or it goes on believing that its sheet is open.
        if LocalSheets.isOpen { (router.sheet, router.story) = (nil, nil) }
        LocalSheets.close()
        isAsking = true
    }
}

enum LocalSheets {
    /// A sheet from a single screen has no way to know that a link wants its place.
    @MainActor static func close() {
        guard isOpen else { return }
        root?.dismiss(animated: false)
    }

    @MainActor static var isOpen: Bool { root?.presentedViewController != nil }

    @MainActor private static var root: UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState != .unattached }
        return scene?.windows.first { $0.isKeyWindow }?.rootViewController
    }
}
