import SwiftUI

/// The Inbox tab: chats, groups and questions in one list.
struct InboxView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        InboxHome(inbox: model.inbox, relationships: model.session.people)
            // Nothing of one account may stay on screen for the next one.
            .id(ObjectIdentifier(model.inbox))
    }
}

private struct InboxHome: View {
    let inbox: InboxModel
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(LiveUpdates.self) private var live
    @Environment(ToastCenter.self) private var toasts
    @State private var list: InboxListModel
    @State private var sheet: InboxSheet?
    @State private var confirmation: InboxConfirmation?
    @State private var blocking: Author?
    /// What the picker brought back. The next sheet can only open once it is gone.
    @State private var chosen: GameRef?

    init(inbox: InboxModel, relationships: Relationships) {
        self.inbox = inbox
        _list = State(initialValue: InboxListModel(inbox: inbox, relationships: relationships))
    }

    private static let top = "top"

    /// The fixed ones, and one for every game with feedback. The chosen one stays, also when its last message goes.
    private var filters: [InboxFilter] {
        let tags = inbox.tags.map { InboxFilter.feedback($0.tag) }
        let chosen = InboxFilter.fixed.contains(list.filter) || tags.contains(list.filter) ? [] : [list.filter]
        return InboxFilter.fixed + tags + chosen
    }

    var body: some View {
        let rows = list.rows
        ScrollViewReader { reader in
            List {
                search
                Section {
                    InboxRows(rows: rows.shown, list: list, inbox: inbox, sheet: $sheet, confirmation: $confirmation, blocking: $blocking)
                } header: {
                    ChipBar(selection: $list.filter, choices: filters.map { Choice($0, $0.title) }, label: tr("inbox.title"))
                        .pinnedHeader()
                        .textCase(nil)
                        .listRowInsets(EdgeInsets())
                }
            }
            .inboxList()
            .onvoAnimation(value: inbox.moves)
            .accessibilityLabel(tr("inbox.list.rows"))
            .refreshes { await inbox.refresh(list.place) }
            .overlay(alignment: .top) {
                if rows.hasNews {
                    OnvoButton(tr("inbox.list.showUpdates"), icon: .arrowUp, kind: .glass, size: .small) { scrollUp(reader) }
                        .padding(.top, 60)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .onvoAnimation(value: rows.hasNews)
            .onChange(of: list.filter) { scrollUp(reader) }
            .onChange(of: router.stacks[.inbox]?.retaps) {
                scrollUp(reader)
                Task { await inbox.refresh(list.place) }
            }
        }
        .navigationTitle(tr("inbox.title"))
        .toolbar { toolbar }
        .task(id: list.place) { await inbox.show(list.place) }
        .task { await inbox.loadTags() }
        .task {
            for await topics in live.changes(of: [.directMessages, .groups, .questions]) {
                await inbox.refresh(topics, in: list.place)
                if !topics.isDisjoint(with: .directMessages) { await inbox.loadTags() }
            }
        }
        .sheet(item: $sheet, onDismiss: share) { sheet in
            switch sheet {
            case .newMessage: NewMessageSheet()
            case .newGroup: GroupEditorSheet(mode: .create)
            case .shareGame: GamePicker(allowsRooms: true) { chosen = $0 }
            }
        }
        .confirms($confirmation)
        .confirmsBlock($blocking)
    }

    private var search: some View {
        SearchField(text: $list.query, prompt: tr("inbox.list.search"), hasShortcut: true)
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.bottom, OnvoSpacing.xs)
            .inboxListRow()
            .id(Self.top)
            // The first thing that scrolls away, so it tells whether the reader is at the top.
            .onAppear { list.reachedTop() }
            .onDisappear { list.leftTop() }
    }

    private func scrollUp(_ reader: ScrollViewProxy) {
        list.reachedTop()
        withOnvoAnimation(OnvoMotion.layout) { reader.scrollTo(Self.top, anchor: .top) }
    }

    /// Sending needs the whole game, and the picker gives only its card.
    private func share() {
        guard let ref = chosen else { return }
        chosen = nil
        Task {
            do {
                let game = try await inbox.api.games.card(ref.id)
                var room: GameShareRoom?
                if ref.kind == .room, let id = ref.room {
                    room = try await inbox.api.rooms.list(ref.id).first { $0.id == id }.map { GameShareRoom(id: $0.id, name: $0.name) }
                }
                router.present(.shareGame(game, room: room))
            } catch {
                toasts.failure(error)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { app.shareMine(.messageLink) } label: { Label(tr("inbox.link.share"), onvo: .share) }.tint(OnvoColor.text)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { sheet = .newMessage } label: { Label(tr("inbox.list.new"), onvo: .compose) }.tint(OnvoColor.text)
                .keyboardShortcut("n")
            InboxMenu { sheet = .newGroup }.tint(OnvoColor.text)
        }
    }
}

private struct InboxMenu: View {
    let onGroup: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(LiveUpdates.self) private var live

    var body: some View {
        Menu {
            Button(action: onGroup) { Label(tr("inbox.list.newGroup"), onvo: .personPlus) }
            Section {
                Button { router.open(Route.inboxShelf(.archive)) } label: { Label(title("inbox.tab.archive", archived), onvo: .archive) }
                Button { router.open(Route.inboxShelf(.sent)) } label: { Label(title("inbox.tab.sent", sent), onvo: .send) }
            }
            Button { router.open(Route.settings(.inbox)) } label: { Label(tr("settings.inboxPrefs.title"), onvo: .sliders) }
        } label: {
            Label(tr("inbox.list.options"), onvo: .more)
        }
    }

    private var archived: Int { live.counts?.archivedQuestions ?? model.status?.counts.archived ?? 0 }
    private var sent: Int { live.counts?.sentQuestions ?? model.status?.counts.sent ?? 0 }

    /// A menu has no place for a badge, so the number stands behind the name.
    private func title(_ key: String, _ count: Int) -> String {
        count > 0 ? tr(key) + " · " + OnvoFormat.compact(count) : tr(key)
    }
}

/// The sheets that start from the inbox.
enum InboxSheet: String, Identifiable {
    case newMessage, newGroup, shareGame

    var id: Self { self }
}

extension InboxFilter {
    @MainActor var title: String {
        switch self {
        case .all: tr("inbox.filter.all")
        case .chats: tr("inbox.filter.chats")
        case .anonymous: tr("inbox.filter.anonymous")
        case .groups: tr("inbox.filter.groups")
        case .games: tr("inbox.filter.games")
        case .feedback(let tag): tr("inbox.tag.feedback", ["game": tag.title])
        }
    }
}

extension View {
    /// How every list of the inbox looks.
    func inboxList() -> some View {
        listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
            .readableWidth()
            .background(OnvoColor.canvas)
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .top, spacing: 0) { OfflineBanner(tr("inbox.list.offline")) }
    }

    func inboxListRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

#if DEBUG
#Preview("Inbox") {
    NavigationStack { InboxView() }.previewsApp()
}
#endif
