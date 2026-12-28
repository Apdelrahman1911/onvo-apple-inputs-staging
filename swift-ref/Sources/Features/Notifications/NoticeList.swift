import SwiftUI

/// The page of one chip. A `List`, because only that brings swipes on rows.
struct NoticeList: View {
    let filter: NotificationFilter
    @Bindable var notices: NotificationsModel
    let requests: FollowRequestsModel
    let preferences: NoticePreferences
    let margin: CGFloat
    let push: PushCard.Access
    let pushDecided: () -> Void
    @Environment(AppRouter.self) private var router
    @AppStorage(PushCard.key) private var pushHiddenUntil = 0.0

    private static let top = "top"

    private var list: PagedList<AppNotification> { notices.list(filter) }
    private var rows: [AppNotification] { list.items.filter(preferences.shows) }

    var body: some View {
        ScrollViewReader { reader in
            List {
                head
                content
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(OnvoSpacing.lg)
            .scrollContentBackground(.hidden)
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .contentMargins(.top, OnvoSpacing.sm, for: .scrollContent)
            .background(OnvoColor.canvas)
            .environment(\.defaultMinListRowHeight, 1)
            .refreshes { await notices.refresh(filter) }
            .onChange(of: notices.scrollsUp) {
                if filter == notices.filter { withOnvoAnimation { reader.scrollTo(Self.top, anchor: .top) } }
            }
        }
        .task { await list.load() }
        // Hidden kinds can fill a whole page. Another one is worth two tries.
        .task(id: "\(list.items.count)/\(rows.isEmpty)") {
            if looksFurther { await list.loadMore() }
        }
        .onvoAnimation(value: rows.map(\.id))
        .onvoAnimation(value: requests.list.items.map(\.id))
    }

    private var looksFurther: Bool {
        rows.isEmpty && !list.items.isEmpty && list.items.count < 90 && list.hasMore && list.moreError == nil
    }

    // MARK: Above the rows

    @ViewBuilder
    private var head: some View {
        if PushCard.isShown(push, hiddenUntil: pushHiddenUntil) {
            Section { PushCard(access: push, decided: pushDecided) }.noticeRow()
        }
        if !requests.list.items.isEmpty {
            Section { FollowRequestsCard(requests: requests) }.noticeRow()
        }
        Section {
            ChipBar(selection: $notices.filter, choices: NotificationFilter.chips.map { Choice($0, tr($0.titleKey)) },
                    label: tr("notif.title"))
                .padding(.horizontal, -OnvoSpacing.page)
                .id(Self.top)
                .onAppear { notices.top(filter, isVisible: true) }
                .onDisappear { notices.top(filter, isVisible: false) }
            if !NetworkStatus.shared.isOnline, !list.items.isEmpty {
                OfflineBanner(tr("profile.offline.saved")).padding(.horizontal, -OnvoSpacing.page)
            } else if let error = list.refreshError {
                InlineErrorState(error: error) { Task { await notices.refresh(filter) } }.padding(.horizontal, -OnvoSpacing.page)
            }
        }
        .plainRow()
    }

    // MARK: Rows

    @ViewBuilder
    private var content: some View {
        switch list.phase {
        case .idle, .loading:
            Section {
                ForEach(0..<4, id: \.self) { _ in
                    SkeletonRow(avatar: 42).padding(.horizontal, -OnvoSpacing.page).frame(minHeight: 72).skeleton()
                }
            }
            .noticeRow()
        case .failed(let error): failure(error)
        case .loaded:
            if rows.isEmpty {
                if looksFurther { loader } else if list.moreError != nil { ending } else { empty }
            } else {
                let days = NoticeDays(rows)
                section("alerts.today", days.today)
                section("alerts.earlier", days.earlier)
                ending
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ rows: [AppNotification]) -> some View {
        if !rows.isEmpty {
            Section {
                ForEach(rows) { notice in
                    NoticeCell(notice: notice, notices: notices, preferences: preferences)
                        .onAppear {
                            // The last rows of a page can be hidden, and nothing would ask for more after them.
                            list.loadMore(after: notice.id == self.rows.last?.id ? list.items.last ?? notice : notice)
                        }
                }
            } header: {
                Text(tr(title)).onvoFont(.headline).foregroundStyle(OnvoColor.text).textCase(nil)
                    .padding(.vertical, OnvoSpacing.xs)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
            }
            .noticeRow()
        }
    }

    @ViewBuilder
    private var ending: some View {
        if list.moreError != nil {
            Section {
                OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary, size: .small) { Task { await list.loadMore() } }
                    .frame(maxWidth: .infinity)
            }
            .plainRow()
        } else if list.isLoadingMore {
            loader
        }
    }

    private var loader: some View {
        Section { ProgressView().frame(maxWidth: .infinity).padding() }.plainRow()
    }

    // MARK: Without rows

    @ViewBuilder
    private var empty: some View {
        Section {
            if filter == .all {
                EmptyState(art: .notifications, title: tr("alerts.empty.title"), message: tr("alerts.empty.text")) {
                    OnvoButton(tr("people.find"), icon: .search) { router.open(Route.search) }
                }
                .frame(maxWidth: .infinity)
            } else {
                EmptyState(art: .notifications, title: tr("alerts.filtered.title")) {
                    OnvoButton(tr("alerts.filtered.action"), kind: .secondary) { notices.filter = .all }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .plainRow()
    }

    private func failure(_ error: APIError) -> some View {
        let isOffline = FailureText(error, isOnline: NetworkStatus.shared.isOnline).kind == .offline
        return Section {
            EmptyState(art: isOffline ? .offline : .broken, title: tr(isOffline ? "profile.offline.title" : "alerts.error"),
                       message: isOffline ? tr("alerts.offline.text") : nil) {
                OnvoButton(tr("common.retry"), icon: .refresh, kind: .secondary) { Task { await list.load() } }
            }
            .frame(maxWidth: .infinity)
        }
        .plainRow()
    }
}

private extension View {
    /// A row on the solid card of its section.
    func noticeRow() -> some View {
        listRowBackground(OnvoColor.card)
            .listRowInsets(EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14))
            .listRowSeparatorTint(OnvoColor.hairline)
    }

    /// A row that is not on a card, such as the chips.
    func plainRow() -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
    }
}
