import SwiftUI

/// The Inbox tab — a native `List` (efficient + lazy) with the native large title
/// and padding (like Discover), a Liquid-Glass DM button in the toolbar, and a
/// segmented switcher pinned under the title. Each tab paginates independently.
/// A floating share button quick-shares your profile.
struct InboxView: View {
    var focusMessageId: String? = nil
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.colorScheme) private var scheme
    enum Segment: String, CaseIterable, Identifiable { case inbox, archive, sent; var id: String { rawValue } }
    @State private var segment: Segment = .inbox

    // Received questions (inbox + archive share this loader, keyed by `archived`).
    @State private var items: [Message] = []
    @State private var cursor: String?
    @State private var hasMore = true
    @State private var loading = false
    @State private var loadedOnce = false
    @State private var failed: String?           // a network error, distinct from "no messages"

    // Sent questions (own pagination).
    @State private var sentItems: [Message] = []
    @State private var sentCursor: String?
    @State private var sentHasMore = true
    @State private var sentLoading = false
    @State private var sentLoadedOnce = false
    @State private var sentFailed: String?

    @State private var replyTo: Message?
    @State private var reportTarget: Message?
    @State private var senderInfo: Message?
    @State private var deleteTarget: Message?
    // A real sender's username to push onto the stack. Driven by a plain button
    // (see `cardContent`) rather than an inline NavigationLink so List rows don't
    // sprout disclosure chevrons.
    @State private var openProfile: String?
    @State private var pendingSeen: Set<String> = []
    @State private var flushedSeen: Set<String> = []
    @State private var revealedFlagged: Set<String> = []
    @State private var muteOverride: [String: Bool] = [:]
    @State private var showShare = false
    @State private var showPremium = false
    @State private var settingsVM = SettingsModel()
    // Share-after-answer: staged while the answer composer dismisses, then presented.
    @State private var pendingShare: SharePost?
    @State private var sharePost: SharePost?

    private struct SharePost: Identifiable {
        let postId: String; let answer: String; let question: String?
        var id: String { postId }
    }

    private var archived: Bool { focusMessageId == nil ? segment == .archive : items.first?.isArchived == true }
    private var plusActive: Bool { model.status?.user.plusActive ?? false }
    /// True while the active segment has no rows yet and is fetching — drives the
    /// centred loading indicator shown on first load and every segment switch.
    private var showLoadingState: Bool {
        switch segment {
        case .sent: sentItems.isEmpty && sentLoading
        case .inbox, .archive: items.isEmpty && loading
        }
    }
    private var username: String { model.status?.user.username ?? "" }
    private var profileURL: URL { OnvoConfig.webBaseURL.appendingPathComponent(username) }

    var body: some View {
        List {
            if focusMessageId == nil {
                Section {
                    segmentBar
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            switch segment {
            case .inbox, .archive: questionSections
            case .sent: sentSections
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(8)
        // Pull the segment tabs up close under the inline title.
        .contentMargins(.top, 6, for: .scrollContent)
        .overlay {
            // A clear, centred loading indicator on every segment switch / first
            // load — so flipping Inbox ↔ Archive ↔ Sent always reads as "loading".
            if showLoadingState {
                ProgressView().controlSize(.large)
                    .transition(.opacity).id(segment)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showLoadingState)
        .overlay(alignment: .bottomTrailing) { if focusMessageId == nil { shareButton } }
        .navigationTitle(tr("inbox.title"))
        // Centered inline title only — drop the big large-title header; the
        // compact title (gear · Inbox · DM) sits in the nav bar at all times.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if focusMessageId == nil {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { InboxPrefsView(vm: settingsVM) } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(.primary)
                            .frame(width: 34, height: 34).glass(.regular, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("settingsNav.inbox"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.messages) {
                        Image(systemName: "paperplane")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(.primary)
                            .frame(width: 34, height: 34)
                            .glass(.regular, in: Circle())
                            .overlay(alignment: .topTrailing) {
                                if (model.status?.counts.unreadMessages ?? 0) > 0 {
                                    Circle().fill(OnvoColor.brand).frame(width: 8, height: 8).offset(x: 1, y: -1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("shell.nav.inbox"))
                }
            }
        }
        .sheet(isPresented: $showShare) {
            ShareSheet(url: profileURL, kind: .profile, text: "@\(username)",
                       avatarUrl: model.status?.user.avatarUrl, displayName: model.status?.user.displayName ?? username,
                       username: username, verified: model.status?.user.isVerified ?? false)
        }
        .sheet(item: $replyTo, onDismiss: {
            // Present the share AFTER the composer sheet has fully dismissed (two
            // sheets can't transition at once).
            if let s = pendingShare { sharePost = s; pendingShare = nil }
        }) { q in
            AnswerComposer(question: q) { postId, answer in
                items.removeAll { $0.id == q.id }
                model.markInboxAnswered()
                pendingShare = SharePost(postId: postId, answer: answer, question: q.body)
            }
        }
        .sheet(item: $sharePost) { s in
            if let url = URL(string: OnvoConfig.webBaseURL.absoluteString + "/thread/" + s.postId) {
                ShareSheet(url: url, kind: .post, text: s.answer,
                           avatarUrl: model.status?.user.avatarUrl,
                           displayName: model.status?.user.displayName ?? username,
                           username: model.status?.user.username, verified: model.status?.user.isVerified ?? false,
                           bodyText: s.answer, question: s.question)
            }
        }
        .sheet(item: $reportTarget) { m in ReportSheet(targetType: .message, targetId: m.id) }
        .sheet(item: $senderInfo) { m in SenderInfoSheet(message: m) }
        .sheet(isPresented: $showPremium) { PremiumSheet() }
        .alert(tr("confirm.deleteQuestionTitle"),
               isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button(tr("confirm.delete"), role: .destructive) { if let q = deleteTarget { Task { await delete(q) } } }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: { Text(tr("confirm.deleteQuestionBody")) }
        .navigationDestination(item: $openProfile) { username in
            ProfileView(idOrUsername: username)
        }
        .task { await settingsVM.load(model.api) }
        .task(id: segment) { await loadForSegment() }
        .refreshable { await reload() }
        // When Plus turns on (e.g. just purchased from the who-asked upsell),
        // close the stale sender sheet and reload so the now-unlocked sender
        // hints / read receipts surface on the refreshed rows.
        .onChange(of: plusActive) { _, active in
            guard active else { return }
            senderInfo = nil
            Task { await reload() }
        }
    }

    private var segmentBar: some View {
        Picker("", selection: $segment) {
            Text(tabLabel(tr("inbox.tab.inbox"), model.status?.counts.pendingInbox ?? 0)).tag(Segment.inbox)
            Text(tabLabel(tr("inbox.tab.archive"), model.status?.counts.archived ?? 0)).tag(Segment.archive)
            Text(tabLabel(tr("inbox.tab.sent"), model.status?.counts.sent ?? 0)).tag(Segment.sent)
        }
        .pickerStyle(.segmented)
    }

    /// "Archive 3" when there's a count, plain label otherwise.
    private func tabLabel(_ base: String, _ count: Int) -> String {
        count > 0 ? "\(base) \(count)" : base
    }

    private var shareButton: some View {
        Button { showShare = true } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .glass(.tinted(OnvoColor.brand), in: Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(tr("inbox.shareProfile"))
        .padding(.trailing, OnvoSpacing.lg)
        .padding(.bottom, OnvoSpacing.md)
    }

    // MARK: Received questions

    @ViewBuilder private var questionSections: some View {
        if items.isEmpty, loadedOnce, !loading {
            Section {
                Group {
                    if failed != nil {
                        ErrorStateView { Task { await loadMore(reset: true) } }
                    } else {
                        emptyInbox
                    }
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
        } else {
            ForEach(items) { q in
                Section {
                    cardContent(q)
                        .listRowBackground(OnvoColor.cardFill(scheme))
                        .swipeActions {
                            Button(role: .destructive) { deleteTarget = q } label: { Label(tr("inbox.delete"), systemImage: "trash") }
                            if focusMessageId == nil {
                                if archived {
                                    Button { Task { await unarchive(q) } } label: { Label(tr("inbox.unarchive"), systemImage: "tray.and.arrow.up") }.tint(.gray)
                                } else {
                                    Button { Task { await archive(q) } } label: { Label(tr("inbox.archive"), systemImage: "archivebox") }.tint(.gray)
                                }
                            }
                        }
                        .contextMenu { rowMenu(q) }
                        .task {
                            if !archived { await markSeen(q) }
                            if q.id == items.last?.id { await loadMore() }
                        }
                }
            }
            if loading, !items.isEmpty { Section { ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear) } }
        }
    }

    @ViewBuilder private var emptyInbox: some View {
        if focusMessageId != nil {
            EmptyStateView(art: .inbox, title: tr("notif.unavailable"))
        } else if archived {
            EmptyStateView(art: .archive, title: tr("inbox.archiveEmpty"))
        } else {
            EmptyStateView(art: .inbox, title: tr("inbox.empty"), message: tr("inbox.emptyHint")) {
                Button { showShare = true } label: {
                    Label(tr("inbox.shareProfile"), systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(OnvoColor.brand, in: Capsule())
                }
                .buttonStyle(.plain).padding(.top, OnvoSpacing.xs)
            }
        }
    }

    private func cardContent(_ q: Message) -> some View {
        // Fully data-driven: `q.author` is ALWAYS populated by the server —
        // a real user for named rows, or a canned "ONVO Guest" identity for
        // anon rows (avatar URL, display name, everything). No client-side
        // guest branch, no hardcoded strings for the sender's name. The
        // `q.isAnonymous` flag drives ONLY behavior (the sender-hint chip
        // for Plus, the block-vuse affordance), not display.
        //
        // Real-user senders are tappable to open their profile. Anon rows use
        // the canned guest identity (`author.id == "guest"`) — those aren't a
        // real account and must NOT navigate anywhere (the sentinel username
        // would either 404 or hit a case-insensitive lookup collision).
        //
        // Navigation goes through a `Button` + `navigationDestination(item:)`
        // (not an inline `NavigationLink`): a value-based NavigationLink inside a
        // `List` row injects a disclosure chevron for EVERY link — which is what
        // stacked ">" arrows and mangled the header. A plain button carries no
        // chevron.
        let profileUsername: String? = {
            guard !q.isAnonymous, let a = q.author, a.id != "guest", !a.username.isEmpty else { return nil }
            return a.username
        }()
        return VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            HStack(alignment: .top, spacing: OnvoSpacing.sm) {
                if let username = profileUsername {
                    Button { openProfile = username } label: {
                        Avatar(url: q.author?.avatarUrl, name: q.author?.name ?? "", size: 38)
                    }.buttonStyle(.plain)
                } else {
                    Avatar(url: q.author?.avatarUrl, name: q.author?.name ?? "", size: 38)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if let username = profileUsername {
                            Button { openProfile = username } label: {
                                Text(q.author?.name ?? "")
                                    .font(.subheadline.weight(.semibold))
                            }.buttonStyle(.plain)
                        } else {
                            Text(q.author?.name ?? "")
                                .font(.subheadline.weight(.semibold))
                        }
                        if q.author?.isVerified == true {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.subheadline).foregroundStyle(OnvoColor.verified)
                        }
                        if isBlocked(q) {
                            Label(tr("inbox.blocked"), systemImage: "hand.raised.fill")
                                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary).labelStyle(.titleAndIcon)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color(.tertiarySystemFill), in: Capsule())
                        }
                        Spacer(minLength: 0)
                        // Time on the name line — sits on the right edge, lining
                        // up with the ⋯ menu below it for a clean, symmetric row.
                        Text(RelativeTime.short(q.createdAt))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    // Handle line: the sender's handle at the same size as the
                    // name. A real sender shows `@username`; an anon sender
                    // (Plus-revealed) shows the API-given id as `#id`.
                    if let username = profileUsername {
                        Button { openProfile = username } label: {
                            Text("@\(username)").font(.subheadline).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.tail)
                        }.buttonStyle(.plain)
                    } else if q.isAnonymous, let id = revealedId(q) {
                        Text(id.hasPrefix("#") ? id : "#\(id)")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
            }

            messageBody(q)
            if (q.mediaUrl != nil || q.media != nil), !(q.flagged && !revealedFlagged.contains(q.id)) {
                MediaEmbed(url: q.mediaUrl ?? "", type: q.mediaType, maxHeight: 200, media: q.media)
            }

            HStack(spacing: OnvoSpacing.md) {
                Button { replyTo = q } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrowshape.turn.up.left")
                        Text(tr("inbox.reply"))
                    }
                    .foregroundStyle(OnvoColor.brand)   // icon + text share one colour
                }
                .buttonStyle(.bordered).controlSize(.small).tint(OnvoColor.brand)
                Button { senderInfo = q } label: { Text(hintLabel(q)) }
                    .buttonStyle(.borderless).controlSize(.small).tint(.secondary)
                Spacer(minLength: 0)
                Menu { rowMenu(q) } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(.secondary)
                        .frame(width: 30, height: 30).contentShape(Rectangle())
                }
            }
            .padding(.top, 2)
        }
        .opacity(isBlocked(q) ? 0.6 : 1)
    }

    @ViewBuilder private func messageBody(_ q: Message) -> some View {
        if let body = q.body, !body.isEmpty {
            if q.flagged, !revealedFlagged.contains(q.id) {
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                    Text(body).font(.body).blur(radius: 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
                    HStack(spacing: OnvoSpacing.sm) {
                        Label(harmLabel(q), systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                        Spacer(minLength: 0)
                        Button(tr("harm.view")) { withAnimation(.easeOut(duration: 0.2)) { _ = revealedFlagged.insert(q.id) } }
                            .font(.caption.weight(.semibold)).buttonStyle(.plain).foregroundStyle(OnvoColor.brand)
                    }
                }
                .padding(OnvoSpacing.sm)
                .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: OnvoRadius.md, style: .continuous))
            } else {
                Text(body).font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .autoDirection(body)
            }
        }
    }

    @ViewBuilder private func rowMenu(_ q: Message) -> some View {
        Button { replyTo = q } label: { Label(tr("inbox.reply"), systemImage: "arrowshape.turn.up.left") }
        Button { senderInfo = q } label: { Label(tr("inbox.senderInfo.title"), systemImage: "eye") }
        if blockTarget(q) != nil {
            Button { Task { await toggleBlock(q) } } label: {
                Label(isBlocked(q) ? tr("inbox.unblock") : tr("inbox.block"),
                      systemImage: isBlocked(q) ? "hand.raised.slash" : "hand.raised")
            }
        }
        if focusMessageId == nil {
            if archived {
                Button { Task { await unarchive(q) } } label: { Label(tr("inbox.unarchive"), systemImage: "tray.and.arrow.up") }
            } else {
                Button { Task { await archive(q) } } label: { Label(tr("inbox.archive"), systemImage: "archivebox") }
            }
        }
        Divider()
        Button(role: .destructive) { reportTarget = q } label: { Label(tr("inbox.report"), systemImage: "flag") }.tint(.red)
        Button(role: .destructive) { deleteTarget = q } label: { Label(tr("inbox.delete"), systemImage: "trash") }.tint(.red)
    }

    private func hintLabel(_ q: Message) -> String {
        if case .revealed = q.senderHint { return tr("inbox.senderInfo.view") }
        return tr("inbox.senderInfo.title")
    }
    private func harmLabel(_ q: Message) -> String {
        if let r = q.flaggedReason, !r.isEmpty { return tr("harm.labelReason", ["reason": r]) }
        return tr("harm.label")
    }
    private func revealedId(_ q: Message) -> String? {
        if case .revealed(let id, _, _) = q.senderHint { return id }
        return nil
    }
    /// Who a block from this inbox row targets: a real account when the sender
    /// isn't anonymous (so they're listed as that user, not "ONVO Guest"),
    /// otherwise the anonymous vuse alias. `key` namespaces the optimistic override.
    private func blockTarget(_ q: Message) -> (key: String, userId: String?, vuse: String?)? {
        if !q.isAnonymous, let a = q.author { return ("u:\(a.id)", a.id, nil) }
        if let v = q.senderVuse { return ("v:\(v)", nil, v) }
        return nil
    }
    private func isBlocked(_ q: Message) -> Bool {
        if let t = blockTarget(q), let o = muteOverride[t.key] { return o }
        return q.senderMuted
    }
    private func toggleBlock(_ q: Message) async {
        guard let t = blockTarget(q) else { return }
        let nowBlocked = !isBlocked(q)
        muteOverride[t.key] = nowBlocked
        do {
            if let uid = t.userId {
                if nowBlocked { try await model.api.users.mute(userId: uid) }
                else { try await model.api.users.unmute(userId: uid) }
            } else if let vuse = t.vuse {
                if nowBlocked { try await model.api.users.muteVuse(vuse) }
                else { try await model.api.users.unmuteVuse(vuse) }
            }
        } catch {
            muteOverride[t.key] = !nowBlocked
            toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    // MARK: Sent

    @ViewBuilder private var sentSections: some View {
        if sentItems.isEmpty, sentLoadedOnce, !sentLoading {
            Section {
                Group {
                    if sentFailed != nil {
                        ErrorStateView { Task { await loadSent(reset: true) } }
                    } else {
                        EmptyStateView(art: .sent, title: tr("sent.sent"), message: tr("inbox.sentEmpty"))
                    }
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
        } else {
            ForEach(sentItems) { m in
                Section {
                    sentRow(m)
                        .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
                        .listRowBackground(OnvoColor.cardFill(scheme))
                        .task { if m.id == sentItems.last?.id { await loadMoreSent() } }
                }
            }
            if sentLoading, !sentItems.isEmpty { Section { ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear) } }
        }
    }

    @ViewBuilder private func sentRow(_ m: Message) -> some View {
        // Answered questions open the published post; pending ones are static.
        if m.sentStatus?.answered == true, let postId = m.postId {
            NavigationLink(value: Route.thread(postId: postId)) { sentRowContent(m) }
        } else {
            sentRowContent(m)
        }
    }

    private func sentRowContent(_ m: Message) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            Avatar(url: m.author?.avatarUrl, name: m.author?.name ?? tr("inbox.someone"), size: 44)
            VStack(alignment: .leading, spacing: 6) {
                Text(m.author?.name ?? tr("inbox.someone")).font(.subheadline.weight(.semibold))
                if let body = m.body {
                    Text(body).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading).autoDirection(body)
                }
                statusBadge(m)
            }
            Spacer(minLength: 0)
            if m.sentStatus?.answered != true {
                // Unsend is onvo Plus. A tidy menu replaces the old full-screen
                // dialog; non-subscribers are routed to the paywall instead.
                Menu {
                    if plusActive {
                        Button(role: .destructive) { Task { await unsend(m) } } label: {
                            Label(tr("sent.unsend"), systemImage: "arrow.uturn.backward")
                        }
                    } else {
                        Button { showPremium = true } label: {
                            Label(tr("sent.bannerCta"), systemImage: "sparkles")
                        }
                    }
                } label: {
                    // Always the unsend glyph so it's recognisable; non-subscribers
                    // get the "unlock with Plus" item inside the menu.
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(OnvoColor.destructive)
                        .frame(width: 34, height: 34)
                        .background(OnvoColor.destructive.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Native, monochrome status — a subtle label + outline glyph (tight gap). When
    /// the read receipt is locked (non-Plus), the badge is tappable and tinted to
    /// invite an upgrade.
    @ViewBuilder private func statusBadge(_ m: Message) -> some View {
        let s = sentStatusStyle(m)
        if isReceiptLocked(m) {
            Button { showPremium = true } label: { statusLabel(s, tint: OnvoColor.brand) }
                .buttonStyle(.plain)
        } else {
            statusLabel(s, tint: .secondary)
        }
    }

    private func statusLabel(_ s: (text: String, icon: String), tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: s.icon)
            Text(s.text)
        }
        .font(.caption.weight(.medium)).foregroundStyle(tint)
    }

    /// A locked, unanswered read receipt — the "Seen?" upsell state for non-Plus.
    private func isReceiptLocked(_ m: Message) -> Bool {
        guard let s = m.sentStatus, !s.answered else { return false }
        if case .locked = s.receipt { return true }
        return false
    }

    private func sentStatusStyle(_ m: Message) -> (text: String, icon: String) {
        guard let s = m.sentStatus else { return (tr("inbox.pending"), "clock") }
        if s.answered { return (tr("sent.replied"), "checkmark") }
        switch s.receipt {
        case .locked: return (tr("sent.seenLocked"), "lock")
        case .revealed(let status):
            switch status {
            case .sent: return (tr("sent.sent"), "paperplane")
            case .delivered: return (tr("sent.delivered"), "checkmark")
            case .seen: return (tr("sent.seen"), "checkmark.circle")
            }
        }
    }

    // MARK: Loading

    private func loadForSegment() async {
        if segment == .sent {
            if !sentLoadedOnce { await loadSent(reset: true) }
        } else {
            // Inbox + Archive share `items`; clear so the previous tab's rows don't
            // linger, then reload for the new `archived` filter.
            items = []; loadedOnce = false
            await loadMore(reset: true)
        }
    }
    private func reload() async {
        if segment == .sent { await loadSent(reset: true) } else { await loadMore(reset: true) }
    }

    @State private var pageRequest = 0

    private func loadMore(reset: Bool = false) async {
        if reset { cursor = nil; hasMore = true; failed = nil }
        guard hasMore, reset || !loading else { return }
        pageRequest += 1
        let request = pageRequest
        loading = true
        defer { if request == pageRequest { loading = false; loadedOnce = true } }
        do {
            if let focusMessageId {
                let question = try await model.api.posts.question(id: focusMessageId)
                guard request == pageRequest else { return }
                items = question.map { [$0] } ?? []
                hasMore = false
                return
            }
            let page = try await model.api.posts.inbox(cursor: cursor, archived: archived)
            guard request == pageRequest else { return }
            if reset { items = page.items } else { items.appendDeduplicated(page.items) }
            cursor = page.nextCursor; hasMore = page.hasMore && page.nextCursor != nil
            failed = nil
        } catch {
            guard request == pageRequest, !Task.isCancelled else { return }
            // Only surface an error state when there's nothing to show — a failed
            // page-2 shouldn't blank an existing list. This is what made a network
            // error look like "no messages".
            if items.isEmpty { failed = (error as? APIError)?.message ?? tr("toast.networkError") }
            hasMore = false
        }
    }
    private func loadSent(reset: Bool = false) async {
        if reset { sentCursor = nil; sentHasMore = true; sentFailed = nil }
        guard sentHasMore, !sentLoading else { return }
        sentLoading = true; defer { sentLoading = false; sentLoadedOnce = true }
        do {
            let page = try await model.api.posts.sent(cursor: sentCursor)
            if reset { sentItems = page.items } else { sentItems.appendDeduplicated(page.items) }
            sentCursor = page.nextCursor; sentHasMore = page.hasMore && page.nextCursor != nil
            sentFailed = nil
        } catch {
            if sentItems.isEmpty { sentFailed = (error as? APIError)?.message ?? tr("toast.networkError") }
            sentHasMore = false
        }
    }
    private func loadMoreSent() async { if sentHasMore, !sentLoading { await loadSent() } }

    private func archive(_ q: Message) async { await mutate(q) { try await model.api.messages.archive(ids: [q.id]) } }
    private func unarchive(_ q: Message) async { await mutate(q) { try await model.api.messages.unarchive(ids: [q.id]) } }
    private func delete(_ q: Message) async { deleteTarget = nil; await mutate(q) { try await model.api.messages.remove(ids: [q.id]) } }

    private func mutate(_ q: Message, _ action: @escaping () async throws -> Void) async {
        guard let idx = items.firstIndex(where: { $0.id == q.id }) else { return }
        let removed = items.remove(at: idx)
        do { try await action() }
        catch let e as APIError { items.insert(removed, at: min(idx, items.count)); toasts.error(e.message) }
        catch { items.insert(removed, at: min(idx, items.count)); toasts.error(tr("toast.networkError")) }
    }

    private func markSeen(_ q: Message) async {
        guard !q.isSeen, !flushedSeen.contains(q.id) else { return }
        pendingSeen.insert(q.id)
        if pendingSeen.count >= 5 {
            let ids = Array(pendingSeen); pendingSeen.removeAll(); flushedSeen.formUnion(ids)
            try? await model.api.messages.seen(ids: ids)
        }
    }
    private func unsend(_ m: Message) async {
        guard let idx = sentItems.firstIndex(where: { $0.id == m.id }) else { return }
        let removed = sentItems.remove(at: idx)
        do { try await model.api.messages.unsend(messageId: m.id) }
        catch let e as APIError { sentItems.insert(removed, at: min(idx, sentItems.count)); toasts.error(e.message) }
        catch { sentItems.insert(removed, at: min(idx, sentItems.count)); toasts.error(tr("toast.networkError")) }
    }
}
