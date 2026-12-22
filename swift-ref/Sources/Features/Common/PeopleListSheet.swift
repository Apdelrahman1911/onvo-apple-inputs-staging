import SwiftUI

/// Identifiable request that opens the unified ``InteractionsSheet`` via
/// `.sheet(item:)`. Carries the counts so the sheet can decide whether to show a
/// single labelled list or a Likes / Reposts switcher.
struct InteractionsRequest: Identifiable {
    enum Tab: String { case likes, reposts }
    let id = UUID()
    let messageId: String
    let initial: Tab
    let likeCount: Int
    let repostCount: Int
    /// Story engagement uses the stories endpoints and never has reposts.
    var isStory: Bool = false
}

/// One reusable widget for every "who engaged" list — post likers, post
/// reposters, and story likers. The flow adapts to what's there:
/// - only one category has people → no switcher, just that list under its label
///   ("Likes" / "Reposts");
/// - both likes AND reposts exist → a segmented switcher (no separate label) so
///   the user can move between them from inside the same sheet.
/// Opening from "likes" or from "reposts" just sets the initial tab.
struct InteractionsSheet: View {
    let request: InteractionsRequest

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var tab: InteractionsRequest.Tab
    @State private var likers: [Author]?
    @State private var reposters: [Author]?

    init(request: InteractionsRequest) {
        self.request = request
        _tab = State(initialValue: request.initial)
    }

    private var hasLikes: Bool { request.likeCount > 0 }
    private var hasReposts: Bool { !request.isStory && request.repostCount > 0 }
    private var showsTabs: Bool { hasLikes && hasReposts }
    private var current: [Author]? { tab == .likes ? likers : reposters }
    private var title: String { tab == .likes ? tr("post.likes") : tr("post.reposts") }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if showsTabs {
                    Picker("", selection: $tab) {
                        Text(tr("post.likes")).tag(InteractionsRequest.Tab.likes)
                        Text(tr("post.reposts")).tag(InteractionsRequest.Tab.reposts)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, OnvoSpacing.md).padding(.vertical, OnvoSpacing.sm)
                }
                List {
                    if let current { ForEach(current) { UserRow(user: $0) } }
                }
                .listStyle(.insetGrouped)
                .overlay {
                    if current == nil { ProgressView() }
                    else if current?.isEmpty == true {
                        ContentUnavailableView(title, systemImage: tab == .likes ? "heart" : "arrow.2.squarepath")
                    }
                }
            }
            // Tabs ARE the label when both exist; otherwise the category title.
            .navigationTitle(showsTabs ? "" : title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Route.self) { route in
                if case .profile(let u) = route { ProfileView(idOrUsername: u) }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("common.done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task(id: tab) { await load() }
    }

    private func load() async {
        if tab == .likes {
            if likers == nil { likers = (try? await fetchLikers()) ?? [] }
        } else {
            if reposters == nil { reposters = (try? await model.api.posts.reposters(messageId: request.messageId)) ?? [] }
        }
    }

    private func fetchLikers() async throws -> [Author] {
        request.isStory
            ? try await model.api.stories.likers(storyId: request.messageId)
            : try await model.api.posts.likers(messageId: request.messageId)
    }
}
