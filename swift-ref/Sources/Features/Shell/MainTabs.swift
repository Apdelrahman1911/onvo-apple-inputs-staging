import SwiftUI

/// Home, Games, Build, Inbox and You in the system tab bar: Liquid Glass on iOS 26.
struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var phase
    @State private var avatar: UIImage?
    /// Of the window. Only an iPad measures it.
    @State private var width: CGFloat = 0
    private let isPad = UIDevice.current.userInterfaceIdiom == .pad

    var body: some View {
        TabView(selection: selection) {
            tab(.home) { HomeView() }
            tab(.games) { GamesView() }
            tab(.build) { BuildView() }
                .badge(BuildDesk.of(model).badge)
            tab(.inbox) { memberOnly(.messages) { InboxView() } }
                .badge(model.status?.counts.inboxBadge ?? 0)
            tab(.you) { memberOnly(.profile) { YouView() } }
                .badge(model.status?.counts.notificationBadge ?? 0)
        }
        // Not lemon: the icons of every native menu below would take it. `Chrome` colors the open tab.
        .tint(OnvoColor.text)
        .collapsingTabBar()
        .nowPlayingAccessory()
        .onGeometryChange(for: CGFloat.self) { [isPad] in isPad ? $0.size.width : 0 } action: { width = $0 }
        .onChange(of: widths != nil, initial: true) { _, isWide in router.isWide = isWide }
        .sensoryFeedback(.selection, trigger: router.tab)
        .task(id: model.status?.user.avatarUrl) { await loadAvatar() }
        // For the count on Build. Without build chats on this server it asks only once.
        .task(id: model.status?.user.id) { if model.isMember { await BuildDesk.of(model).load() } }
        .onChange(of: phase) { _, phase in
            if phase == .active, model.isMember { Task { await BuildDesk.of(model).load() } }
        }
    }

    private var widths: SplitWidths? { SplitWidths(window: width, hasLargeText: textSize.isAccessibilitySize) }

    /// The setter also runs for a tap on the open tab, which goes back to its root.
    private var selection: Binding<AppTab> {
        Binding(get: { router.tab }, set: { router.select($0) })
    }

    private func tab(_ tab: AppTab, @ViewBuilder root: @escaping () -> some View) -> some View {
        pages(of: tab, root: root)
            .tabItem {
                Label {
                    Text(tr(tab.title))
                } icon: {
                    icon(of: tab, isOpen: router.tab == tab)
                }
            }
            .tag(tab)
    }

    @ViewBuilder
    private func pages(of tab: AppTab, @ViewBuilder root: @escaping () -> some View) -> some View {
        if isPad, tab == .inbox || tab == .build {
            SplitTab(tab: tab, widths: widths, stack: router.stacks[tab]!, root: root)
        } else {
            TabStack(stack: router.stacks[tab]!, root: root)
        }
    }

    @ViewBuilder
    private func icon(of tab: AppTab, isOpen: Bool) -> some View {
        switch tab {
        case .home: Image(onvo: .home, filled: isOpen)
        case .games: Image(onvo: .games, filled: isOpen)
        case .build: Image(onvo: .hammer, filled: isOpen)
        case .inbox: Image(onvo: .inbox, filled: isOpen)
        case .you:
            if let avatar { Image(uiImage: avatar) } else { Image(onvo: .personCircle, filled: isOpen) }
        }
    }

    @ViewBuilder
    private func memberOnly(_ reason: SignInReason, @ViewBuilder content: () -> some View) -> some View {
        if model.isMember { content() } else { GuestInvitation(reason: reason) }
    }

    private func loadAvatar() async {
        guard let raw = model.status?.user.avatarUrl, !raw.isEmpty,
              let url = URL(string: raw, relativeTo: OnvoConfig.webBaseURL),
              let (data, _) = try? await ImageLoader.session.data(from: url),
              // Decoded here, so that drawing the small one does not do it on the main thread.
              let source = await UIImage(data: data)?.byPreparingForDisplay() else { return avatar = nil }
        avatar = TabImages.avatar(source, isSquare: AvatarShape(raw).isSquare)
    }
}

/// The one tab image that keeps its own colors.
private enum TabImages {
    static func avatar(_ source: UIImage, isSquare: Bool) -> UIImage {
        let size = CGSize(width: 27, height: 27)
        return UIGraphicsImageRenderer(size: size).image { _ in
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.width * (isSquare ? 0.26 : 0.5)).addClip()
            let scale = max(size.width / source.size.width, size.height / source.size.height)
            let fitted = CGSize(width: source.size.width * scale, height: source.size.height * scale)
            source.draw(in: CGRect(x: (size.width - fitted.width) / 2, y: (size.height - fitted.height) / 2,
                                   width: fitted.width, height: fitted.height))
        }
        .withRenderingMode(.alwaysOriginal)
    }
}

/// What a guest sees in a tab that only makes sense with an account.
private struct GuestInvitation: View {
    let reason: SignInReason
    @Environment(AppRouter.self) private var router

    var body: some View {
        EmptyState(art: reason == .messages ? .inbox : .profile,
                       title: tr("shell.guest.\(reason.rawValue).title"),
                       message: tr("shell.guest.\(reason.rawValue).message")) {
            VStack(spacing: OnvoSpacing.sm) {
                OnvoButton(tr("shell.guest.signIn")) { router.sheet = .signIn(reason) }
                // Subscribing and restoring work without an account.
                if reason == .profile { OnvoButton(tr("premium.title"), kind: .plain) { router.present(.membership(nil)) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OnvoColor.canvas.ignoresSafeArea())
    }
}
