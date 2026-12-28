import SwiftUI

/// Everything below the chips: rows, or why there are none, and what loads further back.
struct InboxRows: View {
    let rows: [InboxEntry]
    let list: InboxListModel
    let inbox: InboxModel
    @Binding var sheet: InboxSheet?
    @Binding var confirmation: InboxConfirmation?
    @Binding var blocking: Author?
    @Environment(AppRouter.self) private var router

    var body: some View {
        let slices = inbox.slices(list.place)
        let people = list.people(besides: rows)
        if rows.isEmpty, slices.contains(where: { $0.health == .waiting }) {
            SkeletonList(6) { SkeletonRow(avatar: InboxPicture.size) }.padding(.top, OnvoSpacing.md).inboxListRow()
        } else {
            ForEach(rows) { entry in
                InboxRowButton(entry: entry, isShare: list.filter.listsMessages,
                               onConfirm: { confirmation = $0 }, onBlock: { blocking = $0 })
                    .inboxListRow()
            }
            if rows.isEmpty { nothing(slices, hasPeople: !people.isEmpty) }
            if !rows.isEmpty, inbox.hasProblem(list.place), NetworkStatus.shared.isOnline { partialError }
            more(slices)
            if !people.isEmpty { found(people) }
        }
    }

    // MARK: No rows

    @ViewBuilder
    private func nothing(_ slices: [InboxSlice], hasPeople: Bool) -> some View {
        Group {
            if slices.allSatisfy({ $0.health == .failed }) || (!NetworkStatus.shared.isOnline && inbox.hasProblem(list.place)) {
                InboxFailure { Task { await inbox.retry(list.place) } }
            } else if slices.contains(where: { $0.health == .failed }) {
                partialError
            } else if list.isSearching {
                if !hasPeople {
                    EmptyState(art: .search, title: tr("inbox.list.noMatches"), message: tr("inbox.list.noMatchesHint")) {
                        OnvoButton(tr("inbox.list.clearFilters"), kind: .secondary) {
                            list.query = ""
                            list.filter = .all
                        }
                    }
                }
            } else if !slices.contains(where: \.hasMore) {
                InboxStart(filter: list.filter, sheet: $sheet)
            }
        }
        .inboxListRow()
    }

    private var partialError: some View {
        InfoNote(tr("inbox.list.partialError"), icon: .warning, tone: .warning, actionTitle: tr("dm.retry")) {
            Task { await inbox.retry(list.place) }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.sm)
        .inboxListRow()
    }

    // MARK: Further back

    private struct End: Equatable {
        let place: InboxModel.Place
        let round: Int
    }

    @ViewBuilder
    private func more(_ slices: [InboxSlice]) -> some View {
        if !InboxMerger.lagging(slices).isEmpty {
            if list.isSearching {
                // Reading a whole history for each letter is too much, so older rows load on request.
                OnvoButton(tr("inbox.list.searchOlder"), icon: .clock, kind: .secondary, size: .small,
                           isLoading: list.isLoadingMore) { Task { await list.loadMore() } }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, OnvoSpacing.md)
                    .inboxListRow()
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .inboxListRow()
                    // Runs again for as long as pages arrive and this row is in sight.
                    .task(id: End(place: list.place, round: list.round)) { await list.loadMore() }
            }
        }
    }

    private func found(_ people: [Author]) -> some View {
        Group {
            Text(tr("inbox.list.people"))
                .onvoFont(.headline)
                .foregroundStyle(OnvoColor.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, OnvoSpacing.xl)
            ForEach(people) { person in
                PersonRow(person: person, onOpen: { router.show(.direct(ChatPeer(person))) })
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .frame(maxWidth: .infinity, alignment: .leading)
        .inboxListRow()
    }
}

/// Nothing arrived and nothing is saved.
struct InboxFailure: View {
    let retry: () -> Void

    var body: some View {
        if NetworkStatus.shared.isOnline {
            EmptyState(art: .broken, title: tr("inbox.list.error")) {
                OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary, action: retry)
            }
        } else {
            EmptyState(art: .offline, title: tr("inbox.list.offlineEmpty")) {
                OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary, action: retry)
            }
        }
    }
}
