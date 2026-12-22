import SwiftUI

/// A user profile: a clean hero card (avatar, identity, Plus, stats, actions,
/// links) over the user's posts. Used for the Profile tab (current user) and the
/// `profile` route (anyone). Reuses `ThreadCard`.
struct ProfileView: View {
    let idOrUsername: String
    var isRoot = false   // the Profile tab vs a pushed profile

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var vm = ProfileModel()
    @State private var stories = StoriesModel()
    @State private var editVM = SettingsModel()
    @State private var showStory = false
    @State private var showReport = false
    @State private var showAppearance = false
    @State private var showSettings = false
    @State private var showAvatar = false
    @State private var showAsk = false
    @State private var showShareProfile = false
    @State private var webLink: WebLink?
    @State private var followSheet: FollowList.Kind?

    /// `URL` isn't `Identifiable`; wrap it so `.sheet(item:)` can drive the
    /// in-app browser.
    private struct WebLink: Identifiable { let url: URL; var id: String { url.absoluteString } }

    private var webProfileURL: URL? { vm.profile.map { OnvoConfig.webBaseURL.appendingPathComponent($0.username) } }

    /// Index of this profile's story group in the loaded stories feed, if any.
    private func storyIndex(_ profile: Profile) -> Int? {
        guard !profile.isLocked, !profile.isMuted else { return nil }
        return stories.groups.firstIndex { $0.user.id == profile.id }
    }

    var body: some View {
        Group {
            switch vm.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .notFound:
                // Account doesn't exist OR is suspended/deactivated/deleted —
                // the API returns 404 in every case to avoid leaking status.
                // No retry button: the outcome won't change.
                EmptyStateView(art: .profile,
                               title: tr("profile.notFound.title"),
                               message: tr("profile.notFound.message"))
            case .failed:
                ErrorStateView {
                    Task { await vm.load(model.api, idOrUsername: idOrUsername, currentUserId: model.status?.user.id) }
                }
            case .loaded:
                if let profile = vm.profile { profileContent(profile) }
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(vm.profile.map { $0.displayName ?? "@\($0.username)" } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(isPresented: $showReport) {
            if let p = vm.profile { ReportSheet(targetType: .user, targetId: p.id) }
        }
        .sheet(isPresented: $showAppearance) { AppearanceSheet() }
        .sheet(isPresented: $showSettings, onDismiss: {
            Task { await vm.load(model.api, idOrUsername: idOrUsername, currentUserId: model.status?.user.id) }
        }) { SettingsView() }
        .fullScreenCover(isPresented: $showAvatar) {
            if let p = vm.profile {
                AvatarViewer(url: p.avatarUrl, urlLarge: p.avatarUrlLarge, name: p.displayName ?? p.username)
            }
        }
        .sheet(isPresented: $showAsk) {
            if let p = vm.profile { AskComposer(username: p.username) }
        }
        .sheet(isPresented: $showShareProfile) {
            if let p = vm.profile {
                ShareSheet(url: OnvoConfig.webBaseURL.appendingPathComponent(p.username),
                           kind: .profile, text: "@\(p.username)",
                           avatarUrl: p.avatarUrl, displayName: p.displayName ?? p.username,
                           username: p.username, verified: p.isVerified, bodyText: p.bio)
            }
        }
        .sheet(item: $followSheet, onDismiss: {
            Task { await vm.load(model.api, idOrUsername: idOrUsername, currentUserId: model.status?.user.id) }
        }) { kind in
            if let p = vm.profile { FollowList(userId: p.id, username: p.username, kind: kind) }
        }
        .sheet(item: $webLink) { link in SafariView(url: link.url).ignoresSafeArea() }
        .fullScreenCover(isPresented: $showStory) {
            if let p = vm.profile, let idx = storyIndex(p) {
                StoryViewerScreen(stories: stories, startGroupIndex: idx)
            }
        }
        .task(id: idOrUsername) {
            await vm.loadIfNeeded(model.api, idOrUsername: idOrUsername, currentUserId: model.status?.user.id)
        }
        .task { if !stories.loaded { await stories.load(model.api) } }
        .onReceive(NotificationCenter.default.publisher(for: .onvoReplyAdded)) { note in
            if let postId = note.userInfo?["postId"] as? String { vm.applyReplyAdded(postId: postId) }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if vm.profile?.isSelf == true {
                Menu {
                    NavigationLink { OnvoLinkView() } label: { Label(tr("id.title"), systemImage: "qrcode") }
                    Button { showShareProfile = true } label: { Label(tr("share.profileTitle"), systemImage: "square.and.arrow.up") }
                    Button { showSettings = true } label: { Label(tr("settings.title"), systemImage: "gearshape") }
                    Button { showAppearance = true } label: { Label(tr("appearance.theme"), systemImage: "slider.horizontal.3") }
                    Divider()
                    Button(role: .destructive) { Task { await model.logout() } } label: {
                        Label(tr("shell.signOut"), systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .tint(.red)
                } label: { Image(systemName: "ellipsis") }
            } else {
                Menu {
                    Button { showShareProfile = true } label: { Label(tr("share.profileTitle"), systemImage: "square.and.arrow.up") }
                    if let p = vm.profile {
                        Button { Task { await vm.toggleMute(model.api) } } label: {
                            Label(p.isMuted ? tr("profile.unblock") : tr("profile.block"),
                                  systemImage: p.isMuted ? "hand.raised.slash" : "hand.raised")
                        }
                    }
                    Button(role: .destructive) { showReport = true } label: {
                        Label(tr("profile.report"), systemImage: "flag")
                    }
                    .tint(.red)
                } label: { Image(systemName: "ellipsis") }
            }
        }
    }

    private func profileContent(_ profile: Profile) -> some View {
        ScrollView {
            LazyVStack(spacing: OnvoSpacing.md) {
                header(profile)
                if profile.isMuted, !profile.isSelf {
                    blockedNotice
                } else if profile.isLocked {
                    Label(tr(profile.followRequested ? "privacy.pending" : "privacy.locked"), systemImage: "lock.fill")
                        .foregroundStyle(.secondary)
                        .padding()
                } else {
                    ForEach(vm.threads) { thread in
                        ThreadCard(
                            thread: thread,
                            onLike: { Task { await vm.toggleLike(model.api, thread: thread) } },
                            onBookmark: { Task { await vm.toggleBookmark(model.api, thread: thread) } },
                            onRepost: { Task { await vm.toggleRepost(model.api, thread: thread) } },
                            onDeleted: { vm.removeThread(thread.id) }
                        )
                    }
                    if vm.postsFailed {
                        Button(tr("timeline.retry")) { Task { await vm.loadPosts(model.api) } }
                    } else if let cursor = vm.cursor {
                        // Keep a single footer mounted during pagination. A task
                        // on the last card is cancelled when that card scrolls away.
                        ProgressView().frame(maxWidth: .infinity, minHeight: 36)
                            .task(id: cursor) { await vm.loadPosts(model.api) }
                    } else if vm.threads.isEmpty {
                        if vm.postsLoading { SkeletonThreadCard() } else { emptyPosts }
                    }
                }
            }
            .padding(.horizontal, OnvoSpacing.md)
            .padding(.bottom, OnvoSpacing.xl)
        }
        .refreshable {
            await vm.load(model.api, idOrUsername: idOrUsername, currentUserId: model.status?.user.id)
            await stories.load(model.api)
        }
    }

    // MARK: Hero card

    /// Instagram-style header: avatar on the left with the stats spread to its
    /// right, then name + bio left-aligned, then full-width action buttons.
    private func header(_ profile: Profile) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            HStack(spacing: OnvoSpacing.lg) {
                avatar(profile)
                statsRow(profile)
            }
            identity(profile)
            actions(profile)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.top, OnvoSpacing.sm)
    }

    /// Name + verified + handle + bio + links, all left-aligned (under the avatar row).
    private func identity(_ profile: Profile) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(profile.displayName ?? profile.username).font(.title3.weight(.bold))
                if profile.isVerified {
                    Image(systemName: "checkmark.seal.fill").font(.body).foregroundStyle(OnvoColor.verified)
                }
            }
            Text("@\(profile.username)").font(.subheadline).foregroundStyle(.secondary)
            if let bio = profile.bio, !bio.isEmpty {
                Text(bio).font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true).autoDirection(bio)
            }
            if !profile.links.isEmpty { socialLinks(profile).padding(.top, 2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Story ring + tap-to-open when the user has an active story. The ring is a
    /// brand gradient for UNSEEN stories and a quiet grey once all are seen, and
    /// sits with a gap off the avatar (Instagram-style).
    @ViewBuilder private func avatar(_ profile: Profile) -> some View {
        let size: CGFloat = 82
        let name = profile.displayName ?? profile.username
        if let idx = storyIndex(profile) {
            let allSeen = stories.groups[idx].allSeen
            // The ring fits INSIDE the original avatar slot: the photo shrinks by the
            // gap on each side so image + gap + ring stays the same size as a
            // ring-less avatar (no layout growth when a story appears).
            let gap: CGFloat = 4
            Button { showStory = true } label: {
                Avatar(url: profile.avatarUrl, name: name, size: size - gap * 2)
                    .padding(gap)
                    .overlay {
                        Circle().strokeBorder(
                            allSeen ? AnyShapeStyle(Color(.tertiaryLabel)) : AnyShapeStyle(OnvoColor.brandGradient),
                            lineWidth: 2.5)
                    }
                    .frame(width: size, height: size)
            }
            .buttonStyle(.plain)
            // Tap opens the story; long-press falls back to the full-screen photo
            // (the only way to reach it while a story ring is present).
            .simultaneousGesture(LongPressGesture().onEnded { _ in showAvatar = true })
        } else {
            // No story → tap to view the photo full-screen (Instagram-style).
            Button { showAvatar = true } label: { Avatar(url: profile.avatarUrl, name: name, size: size) }
                .buttonStyle(.plain)
        }
    }

    /// Social links as compact, brand-coloured icon buttons, left-aligned to line
    /// up with the name/bio above. A plain `HStack` grew the profile header
    /// horizontally as soon as the account had more than ~6 links, pushing the
    /// whole page wider on iPhone Mini and letting icons clip off the edge.
    /// Wrapping into rows via an adaptive `LazyVGrid` keeps them left-aligned,
    /// adds extra rows when needed, and never exceeds the viewport width.
    private func socialLinks(_ profile: Profile) -> some View {
        let cell = GridItem(.adaptive(minimum: 26, maximum: 26), spacing: OnvoSpacing.md, alignment: .leading)
        return LazyVGrid(columns: [cell], alignment: .leading, spacing: OnvoSpacing.md) {
            ForEach(profile.links) { link in
                if let url = link.resolvedURL {
                    Link(destination: url) { socialIcon(link.type) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func socialIcon(_ type: LinkType) -> some View {
        // Real platform glyph (the web's social icon set, tintable template),
        // rendered in one uniform colour so the row reads evenly.
        Image(SocialBrand.asset(type)).renderingMode(.template).resizable().scaledToFit()
            .frame(width: 24, height: 24)
            .foregroundStyle(.primary)
    }

    /// Inline stats (Instagram-style): three columns, no container box.
    private func statsRow(_ profile: Profile) -> some View {
        HStack(spacing: 0) {
            stat(profile.counts.threads, tr("profile.threadsLabel"))
            Button { followSheet = .followers } label: { stat(profile.counts.followers, tr("profile.followers")) }
                .buttonStyle(.plain).disabled(profile.isLocked)
            Button { followSheet = .following } label: { stat(profile.counts.following, tr("profile.following")) }
                .buttonStyle(.plain).disabled(profile.isLocked)
        }
        .frame(maxWidth: .infinity)
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(n.formatted(.number.notation(.compactName))).font(.title3.weight(.bold))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    /// Full-width action buttons (Instagram-style): text-only, no borders/icons.
    /// The primary action is brand-filled; the secondary is a soft grey.
    @ViewBuilder
    private func actions(_ profile: Profile) -> some View {
        HStack(spacing: OnvoSpacing.sm) {
            if profile.isSelf {
                // Direct navigation to the SAME editor Settings uses (same VM/data),
                // instead of a separate sheet.
                NavigationLink {
                    // Seed the editor from the profile we've already loaded so it
                    // opens filled instantly; it refreshes authoritative data itself.
                    EditProfileView(vm: editVM, prefill: profile)
                } label: {
                    pillLabel(tr("profile.edit"), filled: false)
                }
                .buttonStyle(.plain)
                pillButton(tr("profile.share"), filled: true) { showShareProfile = true }
            } else {
                let followLabel = profile.followRequested ? "privacy.requested" : (profile.isFollowing ? "search.following" : "search.follow")
                pillButton(tr(followLabel), filled: !profile.isFollowing && !profile.followRequested) {
                    Task { await vm.toggleFollow(model) }
                }
                .disabled(vm.updatingFollow || profile.isMuted)
                .accessibilityHint(profile.followRequested ? tr("privacy.cancel") : "")
                pillButton(tr("profile.ask"), filled: false) { showAsk = true }
                if !profile.isMuted {
                    NavigationLink(value: Route.dm(userId: profile.id, username: profile.username)) {
                        Image(systemName: "envelope")
                            .font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                            .frame(width: 44, height: 38)
                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("dm.message"))
                }
            }
            // Compact "open on the web" button — opens in-app, not external Safari.
            Button { if let url = webProfileURL { webLink = WebLink(url: url) } } label: {
                Image(systemName: "safari")
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                    .frame(width: 46, height: 38)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("profile.openWeb"))
        }
    }

    /// A full-width pill — brand-filled (`filled`) or a soft grey fill, both
    /// borderless and text-only. Shared by the action buttons and the edit link.
    private func pillLabel(_ title: String, filled: Bool) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(filled ? .white : .primary)
            .frame(maxWidth: .infinity).frame(height: 38)
            .background(filled ? AnyShapeStyle(OnvoColor.brand) : AnyShapeStyle(Color.primary.opacity(0.07)),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
    private func pillButton(_ title: String, filled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { pillLabel(title, filled: filled) }.buttonStyle(.plain)
    }

    // MARK: Empty / blocked

    /// Icon in a tinted circle, title, optional subtext. `boxed` wraps it in a
    /// `ThreadCard`-matching container (same fill + radius) so it reads as part of
    /// the feed; pass `false` for a clean, borderless empty state on the grouped
    /// background.
    private func stateCard(icon: String, tint: Color, title: String, message: String?,
                           boxed: Bool = true) -> some View {
        VStack(spacing: OnvoSpacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 60, height: 60)
                .background(tint.opacity(0.12), in: Circle())
                .padding(.bottom, OnvoSpacing.xs)
            Text(title).font(.headline).multilineTextAlignment(.center)
            if let message, !message.isEmpty {
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, OnvoSpacing.xl)
        .padding(.horizontal, OnvoSpacing.lg)
        // When boxed, match the post/thread card surface EXACTLY (OnvoColor.cardFill)
        // so a notice reads as one of the feed cards — not a brighter slab.
        .background {
            if boxed {
                RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous)
                    .fill(OnvoColor.cardFill(scheme))
            }
        }
    }

    private var emptyPosts: some View {
        let isSelf = vm.profile?.isSelf == true
        return stateCard(
            icon: "bubble.left.and.bubble.right",
            tint: OnvoColor.brand,
            title: tr("profile.noThreads"),
            message: isSelf ? tr("profile.noThreads.hintYou") : tr("profile.noThreads.hintOther"),
            boxed: false
        )
    }

    private var blockedNotice: some View {
        stateCard(
            icon: "hand.raised.fill",
            tint: Color(.systemGray),
            title: tr("profile.blocked"),
            message: tr("profile.blockedThreads")
        )
    }
}
