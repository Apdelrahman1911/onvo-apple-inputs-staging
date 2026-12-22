import SwiftUI

/// The home timeline. Demonstrates the full read path (auth → feed/home →
/// Thread cards) plus Liquid Glass header chrome and the live appearance sheet.
struct TimelineView: View {
    @Environment(AppModel.self) private var model
    @State private var vm = TimelineModel()
    @State private var stories = StoriesModel()
    @State private var showAppearance = false
    @State private var showCompose = false

    var body: some View {
        content
            .overlay(alignment: .bottomTrailing) { composeButton }
            .sheet(isPresented: $showCompose) { ComposeView { Task { await vm.refresh(model.api) } } }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Image("OnvoWordmark")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 38)
                        .foregroundStyle(.primary)
                        .accessibilityLabel(OnvoConfig.Brand.appName)
                }
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: Route.bookmarks) {
                        Image(systemName: "bookmark")
                    }
                    .accessibilityLabel(tr("bookmarks.title"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    GlassIconButton(systemName: "slider.horizontal.3", diameter: 34) {
                        showAppearance = true
                    }
                }
            }
            .sheet(isPresented: $showAppearance) { AppearanceSheet() }
            .onvoDestinations()
            .task(id: model.relationshipRevision) {
                if model.relationshipRevision == 0 { await vm.loadInitial(model.api) }
                else {
                    await vm.refresh(model.api)
                    await stories.load(model.api)
                }
            }
            .onDisappear { Task { await vm.flushSeen(model.api) } }
            .refreshable {
                // Pull-to-refresh must reload the stories rail too, not just the
                // thread list — otherwise new stories posted by followed users
                // don't appear until app relaunch. Run both in parallel so the
                // spinner reflects the slower of the two, not their sum.
                async let threads: Void = vm.refresh(model.api)
                async let storiesRail: Void = stories.load(model.api)
                _ = await (threads, storiesRail)
            }
            .onReceive(NotificationCenter.default.publisher(for: .onvoReplyAdded)) { note in
                if let postId = note.userInfo?["postId"] as? String { vm.applyReplyAdded(postId: postId) }
            }
    }

    /// Floating compose button. Lives on the timeline root so it's covered when a
    /// thread (or any detail) is pushed.
    private var composeButton: some View {
        Button { showCompose = true } label: {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .glass(.tinted(OnvoColor.brand), in: Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(tr("shell.compose"))
        .padding(.trailing, OnvoSpacing.lg)
        .padding(.bottom, OnvoSpacing.md)
    }

    /// `ScrollView` + `LazyVStack` — the idiomatic feed container for custom
    /// `NavigationLink` cards (a `List` injects disclosure chevrons and
    /// double-activates the push for NavigationLink rows). `LazyVStack` lazily
    /// builds rows as they scroll in; pagination keeps the working set bounded.
    /// Stories rail is pinned at the top, always shown.
    private var content: some View {
        ScrollView {
            LazyVStack(spacing: OnvoSpacing.md) {
                StoriesRow(stories: stories)
                feedSection
            }
            .padding(.top, OnvoSpacing.xs)
            .padding(.bottom, OnvoSpacing.md)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }

    @ViewBuilder
    private var feedSection: some View {
        if !vm.threads.isEmpty {
            ForEach(Array(vm.threads.enumerated()), id: \.element.id) { index, thread in
                if index == 3 { SuggestedCarousel().padding(.horizontal, OnvoSpacing.md) }
                ThreadCard(
                    thread: thread,
                    onLike: { Task { await vm.toggleLike(model.api, thread: thread) } },
                    onBookmark: { Task { await vm.toggleBookmark(model.api, thread: thread) } },
                    onRepost: { Task { await vm.toggleRepost(model.api, thread: thread) } },
                    onDeleted: { vm.removeThread(thread.id) }
                )
                .padding(.horizontal, OnvoSpacing.md)
                .task {
                    await vm.onCardAppear(model.api, thread: thread)
                    await vm.loadMoreIfNeeded(model.api, currentItem: thread)
                }
            }
            footerRow
        } else {
            stateRow
        }
    }

    @ViewBuilder
    private var footerRow: some View {
        if vm.isLoadingMore {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, OnvoSpacing.lg)
        } else {
            Text(tr("timeline.caughtUp"))
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).padding(.vertical, OnvoSpacing.lg)
        }
    }

    @ViewBuilder
    private var stateRow: some View {
        switch vm.state {
        case .failed(let message): errorInline(message)
        case .loaded: emptyInline
        default:
            // Skeleton placeholders instead of a bare spinner while loading.
            ForEach(0..<4, id: \.self) { _ in
                SkeletonThreadCard().padding(.horizontal, OnvoSpacing.md)
            }
        }
    }

    private var emptyInline: some View {
        EmptyStateView(art: .timeline, title: tr("timeline.empty"), message: tr("timeline.emptyHint"))
    }

    private func errorInline(_ message: String) -> some View {
        ErrorStateView { Task { await vm.loadInitial(model.api) } }
    }
}
