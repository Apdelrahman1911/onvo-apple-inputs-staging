import SwiftUI

/// Archived questions, or the ones this person asked.
struct InboxFolderView: View {
    let folder: AppLink.InboxShelf
    @Environment(AppModel.self) private var model
    @Environment(LiveUpdates.self) private var live
    @State private var confirmation: InboxConfirmation?
    @State private var blocking: Author?

    private var inbox: InboxModel { model.inbox }
    private var place: InboxModel.Place { .folder(folder) }

    var body: some View {
        let rows = inbox.rows(place)
        let slice = inbox.slices(place)[0]
        List {
            if rows.isEmpty {
                empty(slice).inboxListRow()
            } else {
                ForEach(rows) { entry in
                    InboxRowButton(entry: entry, onConfirm: { confirmation = $0 }, onBlock: { blocking = $0 }).inboxListRow()
                }
                end(slice).inboxListRow()
            }
        }
        .inboxList()
        .onvoAnimation(value: inbox.moves)
        .refreshes { await inbox.refresh(place) }
        .navigationTitle(tr(folder == .archive ? "inbox.tab.archive" : "inbox.tab.sent"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await inbox.show(place) }
        .task {
            for await topics in live.changes(of: .questions) { await inbox.refresh(topics, in: place) }
        }
        .confirms($confirmation)
        .confirmsBlock($blocking)
    }

    @ViewBuilder
    private func empty(_ slice: InboxSlice) -> some View {
        switch slice.health {
        case .waiting:
            SkeletonList(6) { SkeletonRow(avatar: InboxPicture.size) }.padding(.top, OnvoSpacing.md)
        case .failed:
            InboxFailure { Task { await inbox.retry(place) } }
        case .ready:
            EmptyState(art: folder == .archive ? .archive : .sent, title: tr(folder == .archive ? "inbox.archiveEmpty" : "inbox.sentEmpty"))
        }
    }

    @ViewBuilder
    private func end(_ slice: InboxSlice) -> some View {
        if slice.health == .failed {
            InfoNote(tr("inbox.list.partialError"), icon: .warning, tone: .warning, actionTitle: tr("dm.retry")) {
                Task { await inbox.retry(place) }
            }
            .padding(OnvoSpacing.page)
        } else if slice.hasMore {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 56)
                .task(id: inbox.readCount(place)) { await inbox.loadMore(place) }
        }
    }
}
