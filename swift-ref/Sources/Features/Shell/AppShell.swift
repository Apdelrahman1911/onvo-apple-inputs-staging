import SwiftUI
import UIKit

/// The signed-in tab shell: Timeline · Discover · Inbox · Notifications ·
/// Profile, with a floating Liquid Glass compose button. Each tab owns a
/// `NavigationStack`. Badge counts come from `/auth/status`.
struct AppShell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var selection: Tab = .timeline
    @State private var avatarIcon: UIImage?
    @AppStorage("onvo_verify_dismissed") private var verifyDismissed = false
    @State private var webModal: Status.WebModal?
    // One consideration per app open: set when we evaluate the modal on a launch /
    // foreground, reset when the app backgrounds — so each open counts once toward
    // the modal's impression cap (no double-count from .task + .onChange + scene).
    @State private var consideredWebModalThisOpen = false
    // Server-driven native dialog (alert) — same once-per-open consideration.
    @State private var appDialog: Status.AppDialog?
    @State private var consideredDialogThisOpen = false
    private let pushRouter = PushRouter.shared

    // Per-tab navigation paths so a tapped push can deep-link onto the right
    // stack. Each tab's root already installs `.onvoDestinations()`, so appending
    // a `Route` here pushes the matching screen.
    @State private var timelinePath: [Route] = []
    @State private var inboxPath: [Route] = []
    @State private var notificationsPath: [Route] = []
    @State private var profilePath: [Route] = []
    // A story to open full-screen from a story-activity push (owner's own story).
    @State private var pendingStoryId: String?
    // Screenshot/demo: present the onvo Plus paywall when routed to "plus".
    @State private var demoPlus = false
    // Screenshot/demo: present the share sheet when routed to "share".
    @State private var demoShare = false
    // Screenshot/demo: present Settings when routed to "settings".
    @State private var demoSettings = false

    enum Tab: Hashable { case timeline, discover, inbox, notifications, profile }

    var body: some View {
        // Banner ABOVE the tabs (not a safeAreaInset over them) so it never
        // overlaps a tab's navigation bar — an inset banner was covering the
        // compact inbox header + its DM button.
        VStack(spacing: 0) {
            if let user = model.status?.user, !user.emailVerified, !verifyDismissed {
                VerifyEmailBanner(onDismiss: { verifyDismissed = true })
            }
            tabs
        }
        .task(id: model.status?.user.avatarUrl) { await loadAvatarIcon() }
        // Self-heal Apple Plus on cold launch and on every return to foreground —
        // so a purchase whose link call failed (or a renewal whose webhook never
        // arrived) is reconciled against StoreKit the next time the app opens.
        .task { await model.reconcileAppleEntitlement() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.reconcileAppleEntitlement() }
                presentWebModalIfNeeded()
                presentDialogIfNeeded()
            } else if phase == .background {
                // Next foreground counts as a fresh "app open" toward the cap.
                consideredWebModalThisOpen = false
                consideredDialogThisOpen = false
            }
        }
        // Server-driven webview modal (manual ads): a clean, chrome-less sheet the
        // user can swipe down to dismiss; the server decides if/when to stop sending.
        .task { presentWebModalIfNeeded() }
        .onChange(of: model.status?.webModal) { _, _ in presentWebModalIfNeeded() }
        .sheet(item: $webModal) { modal in
            WebAdModal(modal: modal)
        }
        // Server-driven native dialog (alerts, update prompts, …): title + body,
        // one action button that opens its URL, plus an optional "Not now".
        .task { presentDialogIfNeeded() }
        .onChange(of: model.status?.dialog) { _, _ in presentDialogIfNeeded() }
        .alert(
            appDialog?.title ?? "",
            isPresented: Binding(get: { appDialog != nil }, set: { if !$0 { appDialog = nil } }),
            presenting: appDialog
        ) { dialog in
            // The action button's label is server-provided (e.g. "Update"); the
            // literal is only a safety fallback if the server omits it.
            if let raw = dialog.buttonUrl, let url = URL(string: raw) {
                Button(dialog.buttonLabel ?? "Open") { openURL(url) }
            } else {
                Button(dialog.buttonLabel ?? "OK") { }
            }
            // A non-dismissible dialog (e.g. a forced update) offers only the action.
            if dialog.dismissible ?? true {
                Button(tr("confirm.cancel"), role: .cancel) { }
            }
        } message: { dialog in
            if let body = dialog.body, !body.isEmpty { Text(body) }
        }
        // A tapped push deep-links to the right screen. `.onChange` handles a tap
        // while the app is showing; `.task` handles a cold launch where `pending`
        // was set (by the UN delegate) before this shell mounted.
        .onChange(of: pushRouter.pending) { _, _ in consumePending() }
        .task(id: model.status?.user.id) { consumePending() }
        // Story-activity push → open that story full-screen (the recipient owns it).
        .fullScreenCover(item: Binding(
            get: { pendingStoryId.map(StoryDeepLinkTarget.init) },
            set: { pendingStoryId = $0?.id }
        )) { target in
            StoryDeepLinkView(storyId: target.id)
        }
        // Screenshot/demo: paywall presented full-screen when routed to "plus".
        .fullScreenCover(isPresented: $demoPlus) { PremiumView() }
        .task { applyDemoRoute() }
    }

    /// Screenshot/demo routing: land the launch on the requested screen so a
    /// `simctl` capture renders the real SwiftUI for that screen.
    private func applyDemoRoute() {
        guard DemoMode.isActive else { return }
        switch DemoMode.screen {
        case "discover": selection = .discover
        case "inbox": selection = .inbox
        case "notifications": selection = .notifications
        case "profile": selection = .profile
        case "dm": selection = .inbox; inboxPath = [.messages, .dm(userId: "2", username: "noah")]
        case "story": pendingStoryId = "1"
        case "plus": demoPlus = true
        case "share": selection = .timeline; demoShare = true
        case "settings": selection = .profile; demoSettings = true
        default: selection = .timeline
        }
    }

    /// Map the last tapped push to a destination: switch tab and push a `Route`
    /// onto that tab's path, or present the story viewer. Mirrors the in-app
    /// `NotificationsView.destination(for:)` mapping. Clears `pending` first so a
    /// re-render can't double-consume.
    private func consumePending() {
        guard let p = pushRouter.pending else { return }
        if p.recipientId != nil && model.status == nil { return }
        pushRouter.pending = nil
        if let recipient = p.recipientId, recipient != model.status?.user.id { return }
        switch p.type {
        case "reply", "like", "repost", "bookmark":
            guard let id = p.targetId else { selection = .notifications; return }
            selection = .notifications
            notificationsPath = [.thread(postId: id, messageId: p.messageId)]
        case "follow":
            // `.profile` resolves an id or a username; the follower is the actor.
            guard let who = p.actorId ?? p.actorUsername else { selection = .notifications; return }
            selection = .notifications
            notificationsPath = [.profile(username: who)]
        case "message":
            if p.kind == "dm", let uid = p.actorId {
                selection = .inbox
                inboxPath = [.messages, .dm(userId: uid, username: p.actorUsername ?? "")]
            } else {
                inboxPath = p.targetId.map { [.question(messageId: $0)] } ?? []
                selection = .inbox
            }
        case "story_like", "story_view", "story_comment":
            if let id = p.targetId { pendingStoryId = id }
        default:
            selection = .notifications
        }
    }

    /// Present whatever modal the API hands us — once per app open, so it doesn't
    /// pop twice within a session — and tell the server it was shown. The server
    /// owns the "how many opens" cap and just stops sending the modal when done;
    /// the app keeps no count and knows no limit.
    private func presentWebModalIfNeeded() {
        guard !consideredWebModalThisOpen else { return }
        guard let modal = model.status?.webModal, URL(string: modal.url) != nil else { return }
        consideredWebModalThisOpen = true
        webModal = modal
        Task { try? await model.api.auth.markWebviewSeen(modal.id) }
    }

    /// Present the server-driven native dialog the API handed us — once per app
    /// open — and report the impression. Same dumb-client contract as the webview
    /// modal: the server owns who sees it, the cap, and any version gating.
    private func presentDialogIfNeeded() {
        guard !consideredDialogThisOpen else { return }
        guard let dialog = model.status?.dialog else { return }
        consideredDialogThisOpen = true
        appDialog = dialog
        Task { try? await model.api.auth.markDialogSeen(dialog.id) }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            NavigationStack(path: $timelinePath) { TimelineView() }
                .tabItem { Label(tr("shell.nav.timeline"), systemImage: "house") }
                .tag(Tab.timeline)

            NavigationStack { DiscoverView() }
                .tabItem { Label(tr("shell.nav.discover"), systemImage: "safari") }
                .tag(Tab.discover)

            NavigationStack(path: $inboxPath) { InboxView().onvoDestinations() }
                .tabItem { Label(tr("shell.nav.inbox"), systemImage: "tray") }
                .badge(model.status?.counts.inboxBadge ?? 0)
                .tag(Tab.inbox)

            NavigationStack(path: $notificationsPath) {
                NotificationsView { notification in
                    if let post = notification.postId {
                        notificationsPath.append(.thread(postId: post, messageId: notification.messageId))
                    } else if let user = notification.profileTarget {
                        notificationsPath.append(.profile(username: user))
                    } else if let story = notification.storyId {
                        pendingStoryId = story
                    } else if let id = notification.inboxId {
                        inboxPath = [.question(messageId: id)]
                        selection = .inbox
                    }
                }
            }
                .tabItem { Label(tr("shell.nav.notifications"), systemImage: "bell") }
                .badge(model.status?.counts.notificationBadge ?? 0)
                .tag(Tab.notifications)

            NavigationStack(path: $profilePath) {
                ProfileView(idOrUsername: currentUserHandle, isRoot: true).onvoDestinations()
            }
            .tabItem {
                Label {
                    Text(tr("shell.nav.profile"))
                } icon: {
                    if let avatarIcon {
                        Image(uiImage: avatarIcon)
                    } else {
                        Image(systemName: "person.crop.circle")
                    }
                }
            }
            .tag(Tab.profile)
        }
        // Screenshot/demo: the "share it everywhere" sheet — a Q&A answer card with
        // the per-platform share row. Attached here (not the outer VStack) so it
        // doesn't collide with the server-modal sheet.
        .sheet(isPresented: $demoShare) {
            ShareSheet(
                url: OnvoConfig.webBaseURL.appendingPathComponent("maya"),
                kind: .post,
                text: "consistency beats motivation 💜",
                avatarUrl: DemoFixtures.avatar("maya"),
                displayName: "Maya Adeyemi",
                username: "maya",
                verified: true,
                bodyText: "consistency beats motivation — show up on the boring days and the rest follows 💜",
                question: "best advice you'd give your younger self?"
            )
        }
        // Screenshot/demo: the full Settings screen.
        .fullScreenCover(isPresented: $demoSettings) { SettingsView() }
    }

    private var currentUserHandle: String {
        model.status?.user.username ?? model.status?.user.id ?? ""
    }

    /// Load the current user's avatar into a circular, full-colour image for the
    /// Profile tab (tab-bar icons template-render unless the image is original).
    private func loadAvatarIcon() async {
        guard let raw = model.status?.user.avatarUrl, !raw.isEmpty,
              let url = raw.hasPrefix("http") ? URL(string: raw) : URL(string: raw, relativeTo: OnvoConfig.webBaseURL),
              let (data, _) = try? await ImageLoader.session.data(from: url),
              let source = UIImage(data: data) else { avatarIcon = nil; return }
        avatarIcon = Self.circularIcon(source, side: 28)
    }

    private static func circularIcon(_ source: UIImage, side: CGFloat) -> UIImage {
        let size = CGSize(width: side, height: side)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            UIBezierPath(ovalIn: CGRect(origin: .zero, size: size)).addClip()
            let scale = max(size.width / source.size.width, size.height / source.size.height)
            let draw = CGSize(width: source.size.width * scale, height: source.size.height * scale)
            source.draw(in: CGRect(x: (size.width - draw.width) / 2, y: (size.height - draw.height) / 2,
                                   width: draw.width, height: draw.height))
        }
        return image.withRenderingMode(.alwaysOriginal)
    }

}
