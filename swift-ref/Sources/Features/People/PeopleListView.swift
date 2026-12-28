import SwiftUI

/// Who follows somebody, and whom they follow.
struct PeopleListView: View {
    private enum Side: Hashable { case followers, following }

    private let username: String
    @State private var side: Side
    @State private var state = LoadState<Profile>.idle
    @State private var lists: (followers: PagedList<Author>, following: PagedList<Author>)?
    @State private var removing: Author?

    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(Relationships.self) private var relationships
    @Environment(\.dismiss) private var dismiss

    init(list: Route.PeopleList) {
        switch list {
        case .followers(let username): (self.username, _side) = (username, State(initialValue: .followers))
        case .following(let username): (self.username, _side) = (username, State(initialValue: .following))
        }
    }

    private var isOwn: Bool { state.value.map { $0.id == app.status?.user.id } ?? false }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OnvoColor.canvas.ignoresSafeArea())
            .navigationTitle(Text(verbatim: OnvoFormat.leftToRight("@\(username)")))
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            // The numbers in the tabs.
            .onChange(of: relationships.ownProfileRevision) { if isOwn { Task { await load() } } }
            .confirmsRemovingFollower($removing)
    }

    @ViewBuilder
    private var content: some View {
        if !app.isMember {
            EmptyState(art: .people, title: tr("shell.guest.profile.title"), message: tr("shell.guest.profile.message")) {
                OnvoButton(tr("shell.guest.signIn")) { router.asMember(.follow) {} }
            }
        } else if case .failed(let error) = state {
            if error.httpStatus == 404 {
                EmptyState(art: .search, title: tr("profile.notFound.title"), message: tr("profile.notFound.message"))
            } else if NetworkStatus.shared.isOnline {
                EmptyState(art: .broken, title: tr("people.error"), message: tr("error.hint")) { retry }
            } else {
                EmptyState(art: .offline, title: tr("profile.offline.title"), message: tr("ui.failure.offline.message")) { retry }
            }
        } else {
            page
        }
    }

    private var retry: some View {
        OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary) { Task { await load() } }
    }

    private var page: some View {
        // A `List`, because only that brings swipes on rows.
        List {
            Section {
                Group {
                    if let shown {
                        PeopleRows(list: shown, removes: isOwn && side == .followers, onRemove: { removing = $0 }) { empty }
                    } else {
                        SkeletonList(8) { SkeletonRow(avatar: 44) }.padding(OnvoSpacing.page)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(OnvoColor.canvas)
            } header: {
                PlainTabs(selection: $side, choices: [
                    Choice(.followers, tr("profile.followersLabel"), count: state.value?.counts.followers ?? 0),
                    Choice(.following, tr("profile.followingLabel"), count: state.value?.counts.following ?? 0),
                ], arrangement: .equal)
                .background(OnvoColor.canvas)
                .textCase(nil)
                .listRowInsets(EdgeInsets())
            }
            .listSectionSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .refreshes {
            await shown?.refresh()
            await load()
        }
        .task(id: shown.map(ObjectIdentifier.init)) {
            guard let shown else { return }
            await shown.load()
            // The account just became private.
            if case .failed(let error) = shown.phase, error.httpStatus == 403 { dismiss() }
        }
    }

    private var shown: PagedList<Author>? { side == .followers ? lists?.followers : lists?.following }

    @ViewBuilder
    private var empty: some View {
        switch (side, isOwn) {
        case (.followers, true):
            EmptyState(art: .people, title: tr("people.followers.empty"), message: tr("people.followers.emptyOwn")) {
                OnvoButton(tr("profile.empty.answers.share"), icon: .share) { app.shareMine(.profile) }
            }
        case (.followers, false): EmptyState(art: .people, title: tr("people.followers.empty"))
        case (.following, true):
            EmptyState(art: .people, title: tr("people.following.emptyOwn")) {
                OnvoButton(tr("people.find"), icon: .search) { router.open(.search) }
            }
        case (.following, false): EmptyState(art: .people, title: tr("people.following.empty"))
        }
    }

    private func load() async {
        guard app.isMember else { return }
        state.begin()
        await relationships.loadBlocked()
        do {
            let profile = try await ProfileReads(client: app.api.client).profile(username).value
            if lists == nil {
                lists = (PagedList(app.api.users.followersSource(userId: profile.id)),
                         PagedList(app.api.users.followingSource(userId: profile.id)))
            }
            state.finish(.success(profile))
        } catch {
            state.finish(.failure(error))
        }
    }
}

struct PeopleRows<Empty: View>: View {
    let list: PagedList<Author>
    let removes: Bool
    let onRemove: (Author) -> Void
    @ViewBuilder let empty: () -> Empty

    @Environment(AppRouter.self) private var router
    @Environment(Relationships.self) private var relationships

    /// People that were removed here leave at once, and come back when it fails.
    private var people: [Author] {
        removes ? list.items.filter { !relationships.removedFollowers.contains($0.id) } : list.items
    }

    var body: some View {
        switch list.phase {
        case .idle, .loading: SkeletonList(8) { SkeletonRow(avatar: 44) }.padding(OnvoSpacing.page)
        case .failed(let error): ErrorState(error) { Task { await list.load() } }.padding(.top, OnvoSpacing.xl)
        case .loaded:
            if people.isEmpty, !list.hasMore {
                empty().padding(.top, OnvoSpacing.xl)
            } else {
                ForEach(people) { person in
                    row(person)
                        .peopleColumn()
                        .onAppear { list.loadMore(after: person) }
                        // On the outside, because a list looks for them on its row.
                        .swipeActions(edge: .trailing) {
                            if removes {
                                // Without the destructive role, which takes the row away before anybody confirmed it.
                                Button { onRemove(person) } label: { Label(tr("privacy.remove"), onvo: .personRemove) }
                                    .tint(OnvoColor.danger)
                            }
                        }
                }
                ProfileListEnd(list: list)
            }
        }
    }

    @ViewBuilder
    private func row(_ person: Author) -> some View {
        if removes {
            PersonRow(person: person, onOpen: { open(person) }) {
                OnvoButton(tr("privacy.remove"), kind: .secondary, size: .small) { onRemove(person) }
                    .accessibilityLabel("\(tr("privacy.remove")), \(person.name)")
            }
            .personMenu(person)
        } else {
            PersonRow(person: person, onOpen: { open(person) }) { FollowControl(person) }.personMenu(person)
        }
    }

    /// A list draws an arrow of its own next to a navigation link.
    private func open(_ person: Author) { router.open(.profile(person)) }
}

#if DEBUG
#Preview("Followers") {
    NavigationStack { PeopleListView(list: .followers(username: "you")).onvoDestinations() }.previewsApp()
}
#endif
