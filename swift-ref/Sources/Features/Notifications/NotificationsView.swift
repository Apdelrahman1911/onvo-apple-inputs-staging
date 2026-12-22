import SwiftUI
import Observation

@MainActor @Observable
final class NotificationsModel {
    /// Filter chips. `all` is the whole engagement feed; the rest map to the
    /// backend `filter` query param (questions/DMs are push-only, never here).
    enum Filter: String, CaseIterable, Identifiable {
        case all, replies, likes, follows
        var id: String { rawValue }
        var query: String? { self == .all ? nil : rawValue }
        var labelKey: String { "notif.filter.\(rawValue)" }
    }

    private(set) var items: [AppNotification] = []
    private(set) var loading = false
    private(set) var failed: String?
    private(set) var filter: Filter = .all
    private var cursor: String?
    private var hasMore = true
    private(set) var followRequests: [Author] = []
    private(set) var requestsCursor: String?
    private(set) var requestsFailed = false
    private(set) var updatingRequests = false

    func loadRequests(_ api: OnvoAPI, more: Bool = false) async {
        guard !updatingRequests else { return }
        updatingRequests = true
        defer { updatingRequests = false }
        do {
            let page = try await api.follow.requests(cursor: more ? requestsCursor : nil)
            if !more { followRequests = [] }
            followRequests.appendDeduplicated(page.items)
            requestsCursor = page.hasMore ? page.nextCursor : nil
            requestsFailed = false
        } catch {
            if !Task.isCancelled { requestsFailed = true }
        }
    }

    func review(_ action: FollowAPI.Action, userId: String, model: AppModel) async {
        guard !updatingRequests else { return }
        updatingRequests = true
        defer { updatingRequests = false }
        do {
            try await model.api.follow.review(action, target: userId)
            followRequests.removeAll { $0.id == userId }
            let previous = model.status?.counts.pendingFollowRequests ?? 0
            model.updateRequestCount(requestsCursor == nil ? followRequests.count : max(previous - 1, followRequests.count + 1))
            if action == .approve { model.relationshipsChanged() }
        } catch {
            requestsFailed = true
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    func loadInitial(_ api: OnvoAPI) async {
        guard items.isEmpty else { return }
        await loadMore(api, reset: true)
    }
    func refresh(_ api: OnvoAPI) async { await loadMore(api, reset: true) }

    /// Switch the active filter and reload from scratch.
    func setFilter(_ f: Filter, _ api: OnvoAPI) async {
        guard f != filter else { return }
        filter = f
        items = []
        await loadMore(api, reset: true)
    }

    private var request = 0

    func loadMore(_ api: OnvoAPI, reset: Bool = false) async {
        if reset { cursor = nil; hasMore = true }
        guard hasMore, reset || !loading else { return }
        request += 1
        let token = request
        loading = true
        defer { if token == request { loading = false } }
        do {
            let page = try await api.notifications.list(cursor: cursor, filter: filter.query)
            guard token == request else { return }
            if reset { items = [] }
            items.appendDeduplicated(page.items)
            cursor = page.nextCursor
            hasMore = page.hasMore && page.nextCursor != nil
            failed = nil
        } catch let e as APIError { guard token == request else { return }; if items.isEmpty { failed = e.message }; hasMore = false }
        catch { guard token == request else { return }; if items.isEmpty { failed = tr("toast.networkError") }; hasMore = false }
    }

    func markRead(_ api: OnvoAPI, _ id: String) async {
        guard let i = items.firstIndex(where: { $0.id == id }), !items[i].read else { return }
        items[i].read = true
        try? await api.notifications.read(id: id)
    }
    func remove(_ api: OnvoAPI, _ id: String) async {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let removed = items.remove(at: idx)
        do {
            try await api.notifications.remove(id: id)
        } catch let e as APIError {
            items.insert(removed, at: min(idx, items.count)); ToastCenter.shared.error(e.message)
        } catch {
            items.insert(removed, at: min(idx, items.count)); ToastCenter.shared.error(tr("toast.networkError"))
        }
    }
    func mute(_ api: OnvoAPI, userId: String) async {
        do { try await api.users.mute(userId: userId) }
        catch let e as APIError { ToastCenter.shared.error(e.message) }
        catch { ToastCenter.shared.error(tr("toast.networkError")) }
    }
    /// Mute all future notifications about a specific post (the "mute this source"
    /// action). Optimistically drops the row; rolls back on failure.
    func muteSource(_ api: OnvoAPI, _ id: String, targetId: String) async {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let removed = items.remove(at: idx)
        do {
            try await api.notifications.muteSource(targetId: targetId)
            ToastCenter.shared.success(tr("notif.mutedSource"))
        } catch let e as APIError {
            items.insert(removed, at: min(idx, items.count)); ToastCenter.shared.error(e.message)
        } catch {
            items.insert(removed, at: min(idx, items.count)); ToastCenter.shared.error(tr("toast.networkError"))
        }
    }
    /// Turn off the notification preference for a given type (web "turn off these").
    func turnOff(_ api: OnvoAPI, type: NotificationType) async {
        guard let info = try? await api.settings.get() else { return }
        var prefs = Preferences.from(info.preferences).notifications
        switch type {
        case .question: prefs.notifyNewQuestion = false
        case .follow: prefs.notifyNewFollower = false
        case .reply: prefs.notifyNewReply = false
        case .like: prefs.notifyNewLike = false
        case .storyLike: prefs.notifyStoryLike = false
        case .storyView: prefs.notifyStoryViews = false
        case .repost, .storyComment: return // no dedicated pref
        }
        try? await api.settings.setNotifications(prefs)
    }
    static func hasPref(_ type: NotificationType) -> Bool {
        switch type { case .repost, .storyComment: return false; default: return true }
    }
}

/// Tactile press feedback for a full-width row: a subtle shrink + fade while
/// held, plus a light haptic the moment it's touched. Tuned softer than the
/// icon-button `PressableButtonStyle` (a 10% shrink reads wrong on a wide row).
private struct PressableRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
            .sensoryFeedback(trigger: configuration.isPressed) { _, pressed in
                pressed ? .impact(weight: .light, intensity: 0.45) : nil
            }
    }
}

/// Notifications list with aggregated actors, read-on-appear, swipe-to-delete,
/// and deep links into the relevant thread/profile.
struct NotificationsView: View {
    let open: (AppNotification) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var vm = NotificationsModel()
    @State private var settingsVM = SettingsModel()

    var body: some View {
        // One scrolling page (filter chips scroll with the rows), inset-grouped
        // rounded cards on the system grouped background — matching the Inbox.
        List {
            Section {
                filterBar
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if showRequests { requestsSection }
            ForEach(vm.items) { n in
                Section {
                    row(n)
                        .listRowBackground(OnvoColor.cardFill(scheme))
                        // Long-press actions; sibling row modifier (not wrapping the
                        // NavigationLink) so it doesn't swallow the row tap.
                        .contextMenu { menu(n) }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { Task { await vm.remove(model.api, n.id) } } label: {
                                Label(tr("notif.remove"), systemImage: "trash")
                            }
                            .tint(.red)
                        }
                        .task {
                            if n.id == vm.items.last?.id { await vm.loadMore(model.api) }
                        }
                }
            }
            if vm.loading {
                Section {
                    ProgressView().frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(8)
        // Pull the filter chips up close under the inline title — matches Inbox.
        .contentMargins(.top, 6, for: .scrollContent)
        .navigationTitle(tr("notif.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { NotifPrefsView(vm: settingsVM) } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel(tr("settingsNav.notifications"))
            }
        }
        .overlay {
            if vm.items.isEmpty, !vm.loading, !showRequests {
                if vm.failed != nil {
                    ErrorStateView { Task { await vm.refresh(model.api) } }
                } else {
                    EmptyStateView(art: .notifications, title: tr("notif.empty"), message: tr("notif.emptyHint"))
                }
            }
        }
        .refreshable {
            await vm.refresh(model.api)
            await vm.loadRequests(model.api)
            if !vm.requestsFailed && vm.requestsCursor == nil { model.updateRequestCount(vm.followRequests.count) }
            model.markNotificationsSeen()
        }
        // Fires on first appearance AND on every tab re-selection: hide the badge
        // immediately, then (re)load — `GET /notifications` marks them seen
        // server-side, including any that arrived since.
        .onAppear {
            model.markNotificationsSeen()
            Task {
                if vm.items.isEmpty { await vm.loadInitial(model.api) } else { await vm.refresh(model.api) }
                model.markNotificationsSeen()
            }
        }
        .task { await settingsVM.load(model.api) }
        .task {
            await vm.loadRequests(model.api)
            if !vm.requestsFailed && vm.requestsCursor == nil { model.updateRequestCount(vm.followRequests.count) }
        }
        .onvoDestinations()
    }

    /// Horizontal filter chips (All · Replies · Likes · Follows).
    private var showRequests: Bool {
        (vm.filter == .all || vm.filter == .follows) &&
            (!vm.followRequests.isEmpty || vm.requestsCursor != nil || vm.requestsFailed)
    }

    private var requestsSection: some View {
        Section(tr("privacy.requests")) {
            ForEach(vm.followRequests) { user in
                VStack(spacing: OnvoSpacing.sm) {
                    UserRow(user: user)
                    HStack(spacing: OnvoSpacing.md) {
                        Button(tr("privacy.approve")) {
                            Task { await vm.review(.approve, userId: user.id, model: model) }
                        }.buttonStyle(.borderedProminent).tint(OnvoColor.brand)
                        Button(tr("privacy.decline")) {
                            Task { await vm.review(.decline, userId: user.id, model: model) }
                        }.buttonStyle(.bordered)
                    }.disabled(vm.updatingRequests)
                }
            }
            if vm.requestsFailed {
                Button(tr("privacy.retry")) { Task { await vm.loadRequests(model.api) } }
            } else if vm.requestsCursor != nil {
                Button(tr("privacy.more")) { Task { await vm.loadRequests(model.api, more: true) } }
                    .disabled(vm.updatingRequests)
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: OnvoSpacing.sm) {
                ForEach(NotificationsModel.Filter.allCases) { f in
                    let selected = vm.filter == f
                    Button { Task { await vm.setFilter(f, model.api) } } label: {
                        Text(tr(f.labelKey))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? .white : .primary)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(selected ? AnyShapeStyle(OnvoColor.brand) : AnyShapeStyle(Color.primary.opacity(0.06)),
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, OnvoSpacing.md).padding(.vertical, OnvoSpacing.xs)
        }
        .sensoryFeedback(.selection, trigger: vm.filter)
    }

    @ViewBuilder
    private func row(_ n: AppNotification) -> some View {
        if n.available {
            Button {
                open(n)
                Task { await vm.markRead(model.api, n.id) }
            } label: {
                rowContent(n).contentShape(Rectangle())
            }
            .buttonStyle(PressableRowStyle())
        } else {
            VStack(alignment: .leading, spacing: 6) {
                rowContent(n).opacity(0.65)
                Text(tr("notif.unavailable")).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func menu(_ n: AppNotification) -> some View {
        if let postId = n.postId {
            Button { Task { await vm.muteSource(model.api, n.id, targetId: postId) } } label: {
                Label(tr("notif.muteSource"), systemImage: "bell.slash")
            }
        }
        if let actor = n.actors.first, !actor.username.isEmpty, !n.isGuest {
            Button { Task { await vm.mute(model.api, userId: actor.id) } } label: {
                Label(tr("notif.mute", ["username": actor.username]), systemImage: "person.slash")
            }
        }
        if NotificationsModel.hasPref(n.type) {
            Button { Task { await vm.turnOff(model.api, type: n.type) } } label: {
                Label(tr("notif.turnOff"), systemImage: "bell.badge.slash")
            }
        }
        Button(role: .destructive) { Task { await vm.remove(model.api, n.id) } } label: {
            Label(tr("notif.remove"), systemImage: "trash")
        }
    }

    private func rowContent(_ n: AppNotification) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            icon(n)
            VStack(alignment: .leading, spacing: 3) {
                // Names + action on the left; timestamp pinned top-right (with the
                // unread dot) so the row stays a single tight block, not three lines.
                HStack(alignment: .top, spacing: 6) {
                    text(n).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    HStack(spacing: 5) {
                        if !n.read { Circle().fill(OnvoColor.brand).frame(width: 7, height: 7) }
                        Text(RelativeTime.short(n.createdAt)).font(.caption2).foregroundStyle(.secondary)
                    }
                    .fixedSize()
                }
                if let preview = n.preview, !preview.isEmpty {
                    Text(preview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            if let media = n.targetMediaUrl, !media.isEmpty, let url = mediaURL(media) {
                mediaThumb(url)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    /// A small thumbnail of the target post's media, shown on the far right.
    private func mediaThumb(_ url: URL) -> some View {
        CachedAsyncImage(url: url) { phase in
            if case .success(let image) = phase {
                image.resizable().scaledToFill()
            } else {
                Color(.secondarySystemBackground)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func mediaURL(_ raw: String) -> URL? {
        raw.hasPrefix("http") ? URL(string: raw) : URL(string: raw, relativeTo: OnvoConfig.webBaseURL)
    }

    @ViewBuilder
    private func icon(_ n: AppNotification) -> some View {
        avatar(n)
            // A small coloured type badge on the avatar (like / follow / reply …)
            // so the notification kind reads at a glance.
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: symbol(n.type))
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(badgeColor(n.type), in: Circle())
                    .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 1.5))
                    .offset(x: 3, y: 3)
            }
    }

    /// Twitter-style: a single 44pt avatar, or — when several people are grouped
    /// into one notification (e.g. "A and B liked …") — up to three overlapping
    /// avatars so the row reads as an aggregate, not one-per-actor.
    @ViewBuilder
    private func avatar(_ n: AppNotification) -> some View {
        if n.isGuest {
            Avatar(url: model.status?.guestAvatarUrl, name: OnvoConfig.Brand.guestName, size: 44,
                   isGuest: model.status?.guestAvatarUrl == nil)
        } else {
            let shown = Array(n.actors.prefix(3)).filter { !$0.username.isEmpty }
            if shown.count >= 2 {
                HStack(spacing: -14) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, a in
                        Avatar(url: a.avatarUrl, name: a.name, size: 32)
                            .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 2))
                    }
                }
            } else if let actor = shown.first {
                Avatar(url: actor.avatarUrl, name: actor.name, size: 44)
            } else {
                Circle().fill(Color(.secondarySystemBackground)).frame(width: 44, height: 44)
            }
        }
    }

    private func badgeColor(_ t: NotificationType) -> Color {
        switch t {
        case .like, .storyLike: OnvoColor.likeActive
        case .follow: OnvoColor.brand
        case .repost: .green
        case .reply, .storyComment, .question: .blue
        case .storyView: .gray
        }
    }

    /// Bold actor names + a regular action clause ("**Alex and Sara** liked your answer").
    private func text(_ n: AppNotification) -> Text {
        let action = tr(actionKey(n.type))
        let lead = n.isGuest ? tr("guest.name") : (n.actors.first?.name ?? "")
        if lead.isEmpty { return Text(action) }
        let names: String
        if n.actorCount <= 1 || n.isGuest {
            names = lead
        } else if n.actorCount == 2, n.actors.count >= 2 {
            names = tr("notif.aggTwo", ["a": lead, "b": n.actors[1].name])
        } else {
            names = tr("notif.aggOthers", ["a": lead, "count": n.actorCount - 1])
        }
        return Text(names).fontWeight(.semibold) + Text(" \(action)").foregroundStyle(.secondary)
    }

    private func actionKey(_ t: NotificationType) -> String {
        switch t {
        case .question: "notif.question"; case .follow: "notif.follow"; case .reply: "notif.reply"
        case .like: "notif.like"; case .repost: "notif.repost"
        case .storyLike: "notif.story_like"; case .storyView: "notif.story_view"; case .storyComment: "notif.story_comment"
        }
    }
    private func symbol(_ t: NotificationType) -> String {
        switch t {
        case .question: "questionmark.bubble"; case .follow: "person.badge.plus"; case .reply: "arrowshape.turn.up.left"
        case .like, .storyLike: "heart.fill"; case .repost: "arrow.2.squarepath"
        case .storyView: "eye"; case .storyComment: "text.bubble"
        }
    }
}
