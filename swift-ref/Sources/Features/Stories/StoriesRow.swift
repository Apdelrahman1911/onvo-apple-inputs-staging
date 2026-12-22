import SwiftUI
import Observation

@MainActor @Observable
final class StoriesModel {
    private(set) var stories: [Story] = []
    private(set) var loaded = false
    private(set) var isLoadingMore = false
    private var cursor: String?
    private var hasMore = true

    init() {}

    /// Seed with a fixed set of stories (deep-link viewer opened from a push):
    /// no paging, already "loaded". `groups` derives one ring per author as usual.
    init(seed: [Story]) {
        stories = seed
        loaded = true
        hasMore = false
    }

    /// First page (also used as a reset after posting / refresh).
    func load(_ api: OnvoAPI) async {
        let page = (try? await api.stories.list()) ?? StoriesPage(items: [], nextCursor: nil, hasMore: false)
        stories = page.items
        cursor = page.nextCursor
        hasMore = page.hasMore && page.nextCursor != nil
        loaded = true
    }

    /// Next page — fired as the rail scrolls near its end. Stops cleanly once the
    /// backend reports no more (following → platform → already-seen exhausted).
    func loadMore(_ api: OnvoAPI) async {
        guard loaded, hasMore, !isLoadingMore, let cursor else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        guard let page = try? await api.stories.list(cursor: cursor) else { hasMore = false; return }
        stories.appendDeduplicated(page.items)
        self.cursor = page.nextCursor
        hasMore = page.hasMore && page.nextCursor != nil
    }
    func markSeen(_ id: String) {
        if let i = stories.firstIndex(where: { $0.id == id }) { stories[i].seen = true }
    }
    func setLiked(_ id: String, _ liked: Bool) {
        guard let i = stories.firstIndex(where: { $0.id == id }) else { return }
        stories[i].liked = liked
        stories[i].likes = max(0, stories[i].likes + (liked ? 1 : -1))
    }

    /// Drop a story from the local rail immediately after a successful
    /// server-side delete. Without this call, the deleted story hangs around
    /// in the tray + viewer until the next full `load()` (i.e. app relaunch),
    /// even though the API row is gone.
    func remove(id: String) {
        stories.removeAll { $0.id == id }
    }

    /// Stories grouped per author (preserving feed order) — one rail ring and one
    /// full-screen page per user, Instagram-style.
    var groups: [StoryGroup] {
        var order: [String] = []
        var byUser: [String: [Story]] = [:]
        for story in stories {
            if byUser[story.user.id] == nil { order.append(story.user.id) }
            byUser[story.user.id, default: []].append(story)
        }
        return order.compactMap { uid in
            guard let items = byUser[uid], let first = items.first else { return nil }
            return StoryGroup(user: first.user, stories: items)
        }
    }
}

/// One author's stories, shown as a single ring / a single swipeable page.
struct StoryGroup: Identifiable {
    let user: Author
    let stories: [Story]
    var id: String { user.id }
    var allSeen: Bool { stories.allSatisfy(\.seen) }
}

/// Horizontal stories rail shown atop the timeline. Tapping opens the full-screen
/// viewer at that user.
struct StoriesRow: View {
    @Environment(AppModel.self) private var model
    @Bindable var stories: StoriesModel
    @State private var viewerGroup: Int?
    @State private var showAdd = false

    var body: some View {
        Group {
            if !stories.loaded {
                StoriesSkeleton()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: OnvoSpacing.md) {
                        // Your story: your own ring when you have an active story (the
                        // server returns it in the feed) — tap to view; otherwise the
                        // add-story cell. Mirrors the web rail.
                        if let myIndex = ownGroupIndex {
                            Button { viewerGroup = myIndex } label: { yourRing(stories.groups[myIndex]) }
                                .buttonStyle(PressableButtonStyle())
                        } else {
                            Button { showAdd = true } label: { addCell }.buttonStyle(PressableButtonStyle())
                        }
                        ForEach(Array(stories.groups.enumerated()), id: \.element.id) { index, group in
                            // Skip your own group here — it's the leading "Your story" cell.
                            if group.user.id != model.status?.user.id {
                                Button { viewerGroup = index } label: { ring(group) }
                                    .buttonStyle(PressableButtonStyle())
                                    // Load the next page as the rail nears its end.
                                    .task(id: group.id) {
                                        if group.id == stories.groups.last?.id { await stories.loadMore(model.api) }
                                    }
                            }
                        }
                        if stories.isLoadingMore {
                            ProgressView().frame(width: 62, height: 62).padding(.top, 1)
                        }
                    }
                    .padding(.horizontal, OnvoSpacing.md)
                    .padding(.vertical, OnvoSpacing.sm)
                }
            }
        }
        .task { if !stories.loaded { await stories.load(model.api) } }
        .sheet(isPresented: $showAdd) { AddStorySheet { Task { await stories.load(model.api) } } }
        .fullScreenCover(item: Binding(get: { viewerGroup.map { IndexBox(id: $0) } },
                                       set: { viewerGroup = $0?.id })) { box in
            StoryViewerScreen(stories: stories, startGroupIndex: box.id)
        }
    }

    /// Index (in `stories.groups`) of the current user's own active story, if any.
    private var ownGroupIndex: Int? {
        guard let id = model.status?.user.id else { return nil }
        return stories.groups.firstIndex { $0.user.id == id }
    }

    /// "Your story" ring when you have an active story — your avatar in a brand
    /// (or seen-gray) ring, tap to view. Mirrors a regular ring but labelled "Your story".
    private func yourRing(_ group: StoryGroup) -> some View {
        VStack(spacing: 4) {
            Avatar(url: model.status?.user.avatarUrl,
                   name: model.status?.user.displayName ?? model.status?.user.username ?? OnvoConfig.Brand.appName,
                   size: 62)
                .padding(3)
                .overlay(
                    Circle().strokeBorder(
                        group.allSeen ? AnyShapeStyle(Color(.tertiaryLabel)) : AnyShapeStyle(OnvoColor.brandGradient),
                        lineWidth: 2.5)
                )
            Text(tr("stories.your")).font(.caption2).lineLimit(1).frame(width: 64)
        }
    }

    /// "Your story" — the user's own avatar with a small add badge (Instagram-style).
    private var addCell: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .bottomTrailing) {
                Avatar(url: model.status?.user.avatarUrl,
                       name: model.status?.user.displayName ?? model.status?.user.username ?? OnvoConfig.Brand.appName,
                       size: 62)
                ZStack {
                    Circle().fill(OnvoColor.brand)
                    Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                }
                .frame(width: 21, height: 21)
                .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 2))
            }
            Text(tr("stories.your")).font(.caption2).lineLimit(1).frame(width: 64)
        }
    }

    private func ring(_ group: StoryGroup) -> some View {
        VStack(spacing: 4) {
            Avatar(url: group.user.avatarUrl, name: group.user.name, size: 62)
                .padding(3)
                .overlay(
                    Circle().strokeBorder(
                        group.allSeen ? AnyShapeStyle(Color(.tertiaryLabel)) : AnyShapeStyle(OnvoColor.brandGradient),
                        lineWidth: 2.5)
                )
            Text(group.user.username).font(.caption2).lineLimit(1).frame(width: 64)
        }
    }
}

struct IndexBox: Identifiable { let id: Int }
