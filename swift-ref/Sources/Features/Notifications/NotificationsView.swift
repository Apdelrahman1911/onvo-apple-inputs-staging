import SwiftUI

/// What happened around the viewer: replies, likes, follows, stories, games, and the people who
/// ask to follow.
struct NotificationsView: View {
    @Environment(AppModel.self) private var model
    @Environment(SettingsStore.self) private var settings
    @State private var screen: NotificationsScreenModels?

    var body: some View {
        Group {
            if !model.isMember {
                guest
            } else if let screen {
                NotificationsPage(notices: screen.notices, requests: screen.requests, preferences: screen.preferences)
            } else {
                OnvoColor.canvas
            }
        }
        .background(OnvoColor.canvas)
        .navigationTitle(tr("notif.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model.isMember, screen == nil else { return }
            screen = NotificationsScreenModels(api: model.api, settings: settings)
        }
    }

    private var guest: some View {
        EmptyState(art: .notifications, title: tr("notif.title"), message: tr("alerts.empty.text")) {
            OnvoButton(tr("shell.guest.signIn")) { model.router.asMember(.notifications) {} }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Made together, because one screen needs all of them.
@MainActor
private struct NotificationsScreenModels {
    let notices: NotificationsModel
    let requests: FollowRequestsModel
    let preferences: NoticePreferences

    init(api: OnvoAPI, settings: SettingsStore) {
        notices = NotificationsModel(api: api)
        requests = FollowRequestsModel(api: api)
        preferences = NoticePreferences(settings: settings)
    }
}

private struct NotificationsPage: View {
    @Bindable var notices: NotificationsModel
    let requests: FollowRequestsModel
    let preferences: NoticePreferences
    @Environment(AppModel.self) private var model
    @Environment(LiveUpdates.self) private var live
    @Environment(\.scenePhase) private var scenePhase
    @State private var push = PushCard.Access.unknown

    private enum Width {
        /// From here on the switches fit beside the list.
        static let split: CGFloat = 960
        static let side: CGFloat = 320
    }

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width >= Width.split
            let column = isWide ? proxy.size.width - Width.side - OnvoSpacing.xl * 2 : proxy.size.width
            HStack(alignment: .top, spacing: 0) {
                lists(margin: max(OnvoSpacing.page, (column - OnvoSize.readable) / 2)).frame(width: column)
                if isWide {
                    ScrollView {
                        NoticePreferencesCard(preferences: preferences).padding(.vertical, OnvoSpacing.lg)
                    }
                    .frame(width: Width.side)
                }
            }
        }
        .overlay(alignment: .top) { updates }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if notices.hasUnread {
                    Button(action: markAll) { Label(tr("alerts.markAll"), onvo: .checkDouble) }.tint(OnvoColor.text)
                }
                NavigationLink(value: Route.settings(.notifications)) { Label(tr("notif.settings"), onvo: .settings) }.tint(OnvoColor.text)
            }
        }
        .task { await preferences.load() }
        .task(id: scenePhase) { if scenePhase == .active { push = await PushCard.currentAccess() } }
        .task {
            // Somebody may have been answered in the full list or on the profile meanwhile.
            await requests.list.refresh()
            for await _ in live.changes(of: .followRequests) { await requests.list.refresh() }
        }
        .task {
            for await _ in live.changes(of: .notifications) {
                await notices.changed(unseen: live.counts?.unreadNotifications ?? 0)
                model.markNotificationsSeen()
            }
        }
        .onAppear { model.markNotificationsSeen() }
    }

    /// The lists stay where they were, so going back to a chip finds the same place.
    private func lists(margin: CGFloat) -> some View {
        ZStack {
            ForEach(notices.opened, id: \.self) { filter in
                let isOpen = filter == notices.filter
                NoticeList(filter: filter, notices: notices, requests: requests, preferences: preferences, margin: margin,
                           push: push, pushDecided: { Task { push = await PushCard.currentAccess() } })
                    .opacity(isOpen ? 1 : 0)
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(!isOpen)
            }
        }
    }

    private var updates: some View {
        VStack {
            if notices.hasUpdates {
                OnvoButton(tr("alerts.updates"), icon: .arrowUp, kind: .inverse, size: .small) {
                    Task { await notices.showUpdates() }
                }
                .padding(.top, OnvoSpacing.sm)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onvoAnimation(value: notices.hasUpdates)
    }

    private func markAll() {
        Haptics.play(.tap)
        Task {
            do { try await notices.markAllRead() } catch { model.toasts.error(tr("settings.account.actionError")) }
        }
    }
}
