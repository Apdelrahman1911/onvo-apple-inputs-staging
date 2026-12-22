import SwiftUI

/// Full-screen story viewer, Instagram-style: a horizontal pager where each page
/// is one author's stories with its own segmented progress + timer. Swipe between
/// users; tap to advance within a user; finishing a user advances to the next.
///
/// Playback state (current user/story, progress, the action bar + its sheets)
/// lives HERE, not inside each page — so the bottom action bar is ONE component
/// that updates for the current story instead of a copy that swipes with every
/// page. The pages are dumb renderers (image + progress + header + tap zones).
struct StoryViewerScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Bindable var stories: StoriesModel
    @State private var groupIndex: Int
    @State private var subIndex = 0
    @State private var progress: Double = 0

    init(stories: StoriesModel, startGroupIndex: Int) {
        self.stories = stories
        _groupIndex = State(initialValue: startGroupIndex)
    }

    @State private var dragX: CGFloat = 0
    @State private var dragY: CGFloat = 0
    @State private var axis: DragAxis?
    @State private var holdPaused = false
    private enum DragAxis { case horizontal, vertical }

    // ONE enum-driven sheet: stacking several `.sheet(isPresented:)` on a single
    // view doesn't reliably present (that's why report/share were dead). The
    // 3-dots menu is a confirmation dialog so the indicator can pause while open.
    private enum StorySheet: Identifiable {
        case comments, viewers, report, share
        case profile(String)
        case interactions(InteractionsRequest)
        var id: String {
            switch self {
            case .comments: "comments"; case .viewers: "viewers"
            case .report: "report"; case .share: "share"
            case .profile(let u): "profile-\(u)"; case .interactions: "interactions"
            }
        }
    }
    @State private var sheet: StorySheet?
    @State private var showCaptionEdit = false
    @State private var captionDraft = ""
    @State private var confirmDelete = false
    @State private var commentCounts: [String: Int] = [:]
    @State private var viewCounts: [String: Int] = [:]
    @State private var holdMenu = false
    /// Stories whose image has loaded — the timer doesn't start until the current
    /// story's image is ready.
    @State private var loadedStoryIds: Set<String> = []

    private struct TimerKey: Equatable { let group: Int; let sub: Int }

    private var groups: [StoryGroup] { stories.groups }
    private var activeGroup: StoryGroup? { groups.indices.contains(groupIndex) ? groups[groupIndex] : nil }
    private var currentStory: Story? {
        guard let g = activeGroup, g.stories.indices.contains(subIndex) else { return nil }
        return g.stories[subIndex]
    }
    private var isOwn: Bool { activeGroup?.user.id == model.status?.user.id && model.status != nil }
    /// True once the current story's image has loaded.
    private var imageReady: Bool { currentStory.map { loadedStoryIds.contains($0.id) } ?? true }
    /// Hold the timer while the image is still loading, a long-press is active, the
    /// 3-dots menu or any sheet is open, or a drag is in flight — without restarting.
    private var paused: Bool {
        !imageReady || holdPaused || holdMenu || axis != nil || sheet != nil || showCaptionEdit || confirmDelete
    }
    /// The action bar belongs to the steady state — hidden the moment a swipe or
    /// dismiss drag begins, then re-shown once it settles on the next story.
    private var chromeVisible: Bool { axis == nil }

    private var dragScale: CGFloat { dragY > 0 ? max(0.86, 1 - dragY / 600) : 1 }
    private var bgOpacity: Double { dragY > 0 ? max(0, 1 - dragY / 480) : 1 }
    private var dragCorner: CGFloat { dragY > 0 ? 24 : 0 }

    private var windowIndices: [Int] {
        guard !groups.isEmpty else { return [] }
        return Array(max(0, groupIndex - 1)...min(groups.count - 1, groupIndex + 1))
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                Color.black.opacity(bgOpacity).ignoresSafeArea()
                pager(size)
                if let story = currentStory {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        actionBar(story)
                    }
                    .padding(.horizontal, OnvoSpacing.md)
                    .padding(.bottom, OnvoSpacing.lg)
                    .opacity(chromeVisible ? 1 : 0)
                    .offset(y: chromeVisible ? 0 : 28)
                    .animation(.easeInOut(duration: 0.2), value: chromeVisible)
                    .allowsHitTesting(chromeVisible)
                }
            }
        }
        .presentationBackground(.clear)
        .statusBarHidden()
        .task(id: TimerKey(group: groupIndex, sub: subIndex)) { await runTimer() }
        .task(id: currentStory?.id) { await loadCommentCount() }
        .task(id: currentStory?.id) { await loadViewCount() }
        .onChange(of: sheet?.id) { _, id in
            if id == nil, let sid = currentStory?.id {
                commentCounts[sid] = nil; viewCounts[sid] = nil
                Task { await loadCommentCount() }
                Task { await loadViewCount() }
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .comments: if let st = currentStory { StoryCommentsSheet(storyId: st.id) }
            case .viewers: if let st = currentStory { StoryViewersSheet(storyId: st.id) }
            case .report: if let st = currentStory { ReportSheet(targetType: .story, targetId: st.id) }
            case .share:
                if let g = activeGroup {
                    ShareSheet(url: OnvoConfig.webBaseURL.appendingPathComponent(g.user.username),
                               kind: .profile, text: "@\(g.user.username)",
                               avatarUrl: g.user.avatarUrl, displayName: g.user.name,
                               username: g.user.username, verified: g.user.isVerified, bodyText: g.user.bio)
                }
            case .profile(let username):
                NavigationStack { ProfileView(idOrUsername: username).onvoDestinations() }
            case .interactions(let req): InteractionsSheet(request: req)
            }
        }
        .alert("Edit caption", isPresented: $showCaptionEdit) {
            TextField("Caption", text: $captionDraft)
            Button(tr("common.save")) { Task { await saveCaption() } }
            Button(tr("common.cancel"), role: .cancel) {}
        }
        .alert("Delete this story?", isPresented: $confirmDelete) {
            Button(tr("inbox.delete"), role: .destructive) { Task { await deleteStory() } }
            Button(tr("common.cancel"), role: .cancel) {}
        }
    }

    // MARK: Pager

    private func pager(_ size: CGSize) -> some View {
        ZStack {
            ForEach(windowIndices, id: \.self) { index in
                UserStoryPage(
                    group: groups[index],
                    subIndex: index == groupIndex ? subIndex : 0,
                    progress: index == groupIndex ? progress : 0,
                    isActive: index == groupIndex,
                    onTapAdvance: { advance($0) },
                    onPressing: { if index == groupIndex { holdPaused = $0 } },
                    onImageLoaded: { loadedStoryIds.insert($0) },
                    onOpenProfile: { sheet = .profile(groups[index].user.username) },
                    onClose: { dismiss() }
                )
                .frame(width: size.width, height: size.height)
                .offset(x: CGFloat(index - groupIndex) * size.width + dragX)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .scaleEffect(dragScale, anchor: .center)
        .clipShape(RoundedRectangle(cornerRadius: dragCorner, style: .continuous))
        .offset(y: dragY)
        .contentShape(Rectangle())
        .gesture(dragGesture(width: size.width))
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                if axis == nil {
                    axis = abs(v.translation.width) >= abs(v.translation.height) ? .horizontal : .vertical
                }
                if axis == .vertical {
                    dragY = max(0, v.translation.height)
                } else {
                    var dx = v.translation.width
                    let atStart = groupIndex == 0 && dx > 0
                    let atEnd = groupIndex >= groups.count - 1 && dx < 0
                    if atStart || atEnd { dx *= 0.3 }
                    dragX = dx
                }
            }
            .onEnded { v in
                if axis == .vertical {
                    if dragY > 140 || v.predictedEndTranslation.height > 320 { dismiss() }
                    else { withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { dragY = 0 } }
                } else {
                    let threshold = width * 0.22
                    var target = groupIndex
                    if v.translation.width <= -threshold && groupIndex < groups.count - 1 { target += 1 }
                    else if v.translation.width >= threshold && groupIndex > 0 { target -= 1 }
                    if target != groupIndex { subIndex = 0; progress = 0 }
                    withAnimation(.easeOut(duration: 0.25)) { groupIndex = target; dragX = 0 }
                }
                axis = nil
            }
    }

    // MARK: Single action bar (updates for the current story)

    /// Two glass containers: the like sits in its own circular pill; comment + the
    /// 3-dots menu share a second pill. Icons share one size/box so none look
    /// oversized.
    private func actionBar(_ story: Story) -> some View {
        HStack(spacing: OnvoSpacing.sm) {
            Spacer(minLength: 0)

            Button { Task { await toggleLike(story) } } label: {
                iconLabel(story.liked ? "heart.fill" : "heart", count: story.likes,
                          tint: story.liked ? OnvoColor.likeActive : .white)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, OnvoSpacing.md)
            .frame(height: 48)
            .glass(.regular, in: Capsule())
            .sensoryFeedback(.impact, trigger: story.liked)

            HStack(spacing: OnvoSpacing.sm) {
                Button { sheet = .comments } label: {
                    iconLabel("bubble.left", count: commentCounts[story.id] ?? 0, tint: .white)
                }
                .buttonStyle(.plain)
                // Your own story: viewers live in the bar (right after comments), not
                // buried in the 3-dots menu — tap the eye to see who watched.
                if isOwn {
                    Button { sheet = .viewers } label: {
                        iconLabel("eye", count: viewCounts[story.id] ?? story.views, tint: .white)
                    }
                    .buttonStyle(.plain)
                }
                Menu {
                    // Tracking the menu content's appear/disappear lets us hold the
                    // progress bar while the menu is open (Menu has no isPresented).
                    Group { actionMenu(story) }
                        .onAppear { holdMenu = true }
                        .onDisappear { holdMenu = false }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 24, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, OnvoSpacing.md)
            .frame(height: 48)
            .glass(.regular, in: Capsule())

            Spacer(minLength: 0)
        }
    }

    /// Uniform icon + optional count. The fixed-width icon box keeps every glyph
    /// the same visual size regardless of the symbol's intrinsic bounds.
    private func iconLabel(_ icon: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 24, height: 24)
                .foregroundStyle(tint)
            if count > 0 { Text("\(count)").font(.subheadline.weight(.semibold)).foregroundStyle(.white) }
        }
    }

    /// The 3-dots native context menu. Each item routes through the single sheet.
    @ViewBuilder private func actionMenu(_ story: Story) -> some View {
        if isOwn {
            Button {
                sheet = .interactions(InteractionsRequest(messageId: story.id, initial: .likes,
                                                          likeCount: story.likes, repostCount: 0, isStory: true))
            } label: { Label(tr("post.likes"), systemImage: "heart") }
            Button { captionDraft = story.caption ?? ""; showCaptionEdit = true } label: { Label(tr("stories.editCaption"), systemImage: "pencil") }
            Button(role: .destructive) { confirmDelete = true } label: { Label(tr("inbox.delete"), systemImage: "trash") }
                .tint(.red)
        } else {
            Button { sheet = .share } label: { Label(tr("share.title"), systemImage: "square.and.arrow.up") }
            Button(role: .destructive) { sheet = .report } label: { Label(tr("report.title"), systemImage: "flag") }
                .tint(.red)
        }
    }

    // MARK: Timer + navigation

    private static let storyDuration: Double = 5

    private func runTimer() async {
        guard let story = currentStory else { return }
        stories.markSeen(story.id)
        Task { try? await model.api.stories.view(storyId: story.id) }
        progress = 0
        let tick: Double = 1.0 / 60.0
        var elapsed: Double = 0
        while elapsed < Self.storyDuration {
            if Task.isCancelled { return }
            if paused { try? await Task.sleep(for: .milliseconds(80)); continue }
            try? await Task.sleep(for: .seconds(tick))
            elapsed += tick
            progress = min(1, elapsed / Self.storyDuration)
        }
        if !Task.isCancelled { advance(1) }
    }

    /// Move within the active user's stories; past the end hands off to the next
    /// user (or dismisses after the last).
    private func advance(_ delta: Int) {
        guard let g = activeGroup else { return }
        let next = subIndex + delta
        if next < 0 { return }
        if next >= g.stories.count {
            if groupIndex + 1 < groups.count {
                subIndex = 0; progress = 0
                withAnimation(.easeOut(duration: 0.25)) { groupIndex += 1 }
            } else {
                dismiss()
            }
            return
        }
        subIndex = next
        progress = 0
    }

    // MARK: Actions

    private func loadCommentCount() async {
        guard let s = currentStory, commentCounts[s.id] == nil else { return }
        if let comments = try? await model.api.stories.comments(storyId: s.id) {
            commentCounts[s.id] = comments.reduce(0) { $0 + 1 + $1.replies.count }
        }
    }

    /// Load the live viewer count for your own story. The denormalized
    /// `viewers_count` column is only backfilled at migration time and never
    /// incremented on new views, so it reads stale/zero — fetch the real viewers
    /// list (owner-only endpoint) and count it, matching the viewers sheet.
    private func loadViewCount() async {
        guard isOwn, let s = currentStory, viewCounts[s.id] == nil else { return }
        if let viewers = try? await model.api.stories.viewers(storyId: s.id) {
            viewCounts[s.id] = viewers.count
        }
    }

    private func saveCaption() async {
        guard let s = currentStory else { return }
        do { try await model.api.stories.editCaption(storyId: s.id, caption: captionDraft) }
        catch { toasts.error((error as? APIError)?.message ?? tr("toast.networkError")) }
    }
    private func deleteStory() async {
        guard let s = currentStory else { return }
        do {
            try await model.api.stories.remove(storyId: s.id)
            // Drop from the local rail immediately; without this the story
            // reappears everywhere (tray + viewer) until the next load()
            // fires, which typically only happens on app relaunch. See
            // StoriesModel.remove().
            stories.remove(id: s.id)
            dismiss()
        } catch {
            toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }
    private func toggleLike(_ story: Story) async {
        let was = story.liked
        stories.setLiked(story.id, !was)
        do {
            let liked = was ? try await model.api.stories.unlike(storyId: story.id)
                            : try await model.api.stories.like(storyId: story.id)
            stories.setLiked(story.id, liked)
        } catch {
            stories.setLiked(story.id, was)
            toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }
}

/// One author's page: image + segmented progress + header + tap zones. Pure
/// presentation — playback and the action bar live in `StoryViewerScreen`.
private struct UserStoryPage: View {
    let group: StoryGroup
    let subIndex: Int
    let progress: Double
    let isActive: Bool
    let onTapAdvance: (Int) -> Void
    let onPressing: (Bool) -> Void
    let onImageLoaded: (String) -> Void
    var onOpenProfile: () -> Void = {}
    let onClose: () -> Void

    private var current: Story? { group.stories.indices.contains(subIndex) ? group.stories[subIndex] : nil }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let story = current {
                CachedAsyncImage(url: imageURL(story.imageUrl)) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                            .onAppear { onImageLoaded(story.id) }
                    case .empty: Color.white.opacity(0.06)   // quiet placeholder, no spinner
                    default:
                        Image(systemName: "photo").font(.largeTitle).foregroundStyle(.white.opacity(0.4))
                            .onAppear { onImageLoaded(story.id) }   // don't hang the timer on a broken image
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                tapZones
                VStack {
                    progressBars
                    header(story)
                    Spacer()
                }
                .padding(.horizontal, OnvoSpacing.md)
            }
        }
    }

    /// Tap left/right to step; press-and-hold to pause. The bottom strip is left
    /// free so the action bar owns it.
    private var tapZones: some View {
        HStack(spacing: 0) {
            TapHoldZone(onTap: { onTapAdvance(-1) }, onPressing: onPressing)
            TapHoldZone(onTap: { onTapAdvance(1) }, onPressing: onPressing)
        }
        .padding(.bottom, 96)
    }

    private var progressBars: some View {
        HStack(spacing: 4) {
            ForEach(group.stories.indices, id: \.self) { i in
                GeometryReader { geo in
                    Capsule().fill(.white.opacity(0.3)).overlay(alignment: .leading) {
                        Capsule().fill(.white)
                            .frame(width: geo.size.width * (i < subIndex ? 1 : (i == subIndex ? progress : 0)))
                    }
                }
                .frame(height: 3)
            }
        }
        .padding(.top, OnvoSpacing.sm)
    }

    private func header(_ story: Story) -> some View {
        HStack(spacing: OnvoSpacing.sm) {
            Button { onOpenProfile() } label: {
                HStack(spacing: OnvoSpacing.sm) {
                    Avatar(url: group.user.avatarUrl, name: group.user.name, size: 34)
                    Text(group.user.username).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    Text(RelativeTime.short(story.createdAt)).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer()
            Button { onClose() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 32, height: 32)
            }
        }
        .padding(.top, OnvoSpacing.sm)
    }

    private func imageURL(_ s: String) -> URL? {
        if s.hasPrefix("http") { return URL(string: s) }
        return URL(string: s, relativeTo: OnvoConfig.webBaseURL)
    }
}

/// A story tap zone: a QUICK tap advances; a press held past ~0.22s only pauses
/// (the long-press marks `held`, so the tap on release is suppressed). A drag
/// never advances — `onTapGesture` rejects movement and the pager owns swipes.
private struct TapHoldZone: View {
    let onTap: () -> Void
    let onPressing: (Bool) -> Void
    @State private var held = false

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { if !held { onTap() } }
            .onLongPressGesture(minimumDuration: 0.22, maximumDistance: 10) {
                held = true                       // crossed the hold threshold → not a tap
            } onPressingChanged: { pressing in
                onPressing(pressing)              // pause while the finger is down
                if pressing { held = false }      // reset at the start of each press
            }
    }
}
