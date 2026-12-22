import SwiftUI

/// Followers / following list for a user, with a segmented switcher between the
/// two. Each tab is cursor-paginated independently. Presented as a sheet.
struct FollowList: View {
    enum Kind: String, Identifiable, CaseIterable { case followers, following; var id: String { rawValue } }

    let userId: String
    let username: String

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemoval: Author?
    @State private var removing = false
    @State private var selected: Kind

    @State private var followers: [Author] = []
    @State private var following: [Author] = []
    @State private var followersCursor: String?
    @State private var followingCursor: String?
    @State private var followersMore = true
    @State private var followingMore = true
    @State private var followersLoaded = false
    @State private var followingLoaded = false
    @State private var pending = Set<Kind>()
    @State private var failed = Set<Kind>()
    private var loading: Bool { pending.contains(selected) }

    init(userId: String, username: String, kind: Kind) {
        self.userId = userId
        self.username = username
        _selected = State(initialValue: kind)
    }

    private var users: [Author] { selected == .followers ? followers : following }

    var body: some View {
        NavigationStack {
            List {
                ForEach(users) { user in
                    Group {
                        if selected == .followers && userId == model.status?.user.id {
                            UserRow(user: user) {
                                Button(tr("privacy.remove")) { confirmRemoval = user }
                                    .buttonStyle(.borderless)
                                    .disabled(removing)
                            }
                        } else {
                            FollowableUserRow(user: user)
                        }
                    }
                        .listRowBackground(Color.clear)   // clean rows on the sheet, no card slab
                        .task { if user.id == users.last?.id { await loadMore() } }
                }
                if failed.contains(selected), !users.isEmpty {
                    Button(tr("timeline.retry")) { Task { await load(selected) } }
                } else if loading, !users.isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .overlay {
                if users.isEmpty, loading {
                    ProgressView()
                } else if users.isEmpty, failed.contains(selected) {
                    Button(tr("timeline.retry")) { Task { await load(selected) } }
                } else if users.isEmpty {
                    ContentUnavailableView(tr(selected == .followers ? "profile.followersLabel" : "profile.followingLabel"),
                                           systemImage: "person.2")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("", selection: $selected) {
                        Text(tr("profile.followersLabel")).tag(Kind.followers)
                        Text(tr("profile.followingLabel")).tag(Kind.following)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }
                ToolbarItem(placement: .confirmationAction) { Button(tr("common.done")) { dismiss() } }
            }
            .navigationDestination(for: Route.self) { route in
                if case .profile(let u) = route { ProfileView(idOrUsername: u) }
            }
        }
        .task(id: selected) { await loadIfNeeded() }
        .confirmationDialog(tr("privacy.removeTitle", ["username": confirmRemoval?.username ?? ""]),
                            isPresented: Binding(get: { confirmRemoval != nil },
                                                 set: { if !$0 { confirmRemoval = nil } }),
                            titleVisibility: .visible, presenting: confirmRemoval) { person in
            Button(tr("privacy.remove"), role: .destructive) {
                Task { await removeFollower(person.id) }
            }
        }
    }

    private func removeFollower(_ id: String) async {
        guard !removing else { return }
        removing = true
        defer { removing = false }
        do {
            try await model.api.follow.review(.remove, target: id)
            followers.removeAll { $0.id == id }
            model.relationshipsChanged()
        } catch {
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    private func loadIfNeeded() async {
        if selected == .followers ? !followersLoaded : !followingLoaded { await load(selected) }
    }
    private func loadMore() async { await load(selected) }

    private func load(_ kind: Kind) async {
        guard !pending.contains(kind) else { return }
        let cursor = kind == .followers ? followersCursor : followingCursor
        let more = kind == .followers ? followersMore : followingMore
        guard more else { return }
        pending.insert(kind)
        failed.remove(kind)
        defer { pending.remove(kind) }
        do {
            let page = kind == .followers
                ? try await model.api.users.followers(userId: userId, cursor: cursor)
                : try await model.api.users.following(userId: userId, cursor: cursor)
            if kind == .followers {
                followers.appendDeduplicated(page.items)
                followersCursor = page.nextCursor
                followersMore = page.hasMore && page.nextCursor != nil
                followersLoaded = true
            } else {
                following.appendDeduplicated(page.items)
                followingCursor = page.nextCursor
                followingMore = page.hasMore && page.nextCursor != nil
                followingLoaded = true
            }
        } catch {
            failed.insert(kind)
        }
    }
}
