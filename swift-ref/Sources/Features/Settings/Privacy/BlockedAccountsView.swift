import SwiftUI

struct BlockedAccountsView: View {
    let list: BlockedAccounts
    @State private var asked: BlockedRow?
    @State private var visited: Author?
    @Environment(AppModel.self) private var app
    @Environment(Relationships.self) private var people
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dynamicTypeSize) private var typeSize
    private var settings = SettingsActions()

    init(list: BlockedAccounts) { self.list = list }

    var body: some View {
        SettingsPage(tr("settings.safety.blocked")) {
            if let rows = list.state.value {
                if rows.isEmpty {
                    EmptyState(art: .people, title: tr("settings.safety.noBlocked"), message: tr("settings.blocked.emptyText"))
                        .frame(maxWidth: .infinity)
                } else {
                    LazyVStack(spacing: 0) { ForEach(rows) { row($0) } }
                        .onvoAnimation(value: rows.map(\.id))
                }
            } else if list.state.error != nil {
                SettingsFailure(tr("settings.blocked.error")) { await list.load() }
            } else {
                SkeletonList(5) { SkeletonRow(avatar: 44) }
            }
        }
        .refreshes { await list.load() }
        .task { await list.load() }
        .sheet(item: $visited) { person in
            // This page is not part of the tab's path, so the profile brings a stack of its own.
            ProfileSheetPage(target: ProfileTarget(handle: person.username, author: person))
        }
        .alert(tr("settings.blocked.unblockTitle", ["name": asked.map(name) ?? ""]),
               isPresented: Binding { asked != nil } set: { if !$0 { asked = nil } }, presenting: asked) { row in
            Button(tr("profile.unblock")) { unblock(row) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { row in
            Text(tr(row.isGuest ? "settings.blocked.unblockGuestText" : "settings.blocked.unblockText"))
        }
    }

    private func name(_ row: BlockedRow) -> String {
        if row.isGuest { return tr("guest.name") }
        return row.isDeleted ? tr("settings.blocked.deleted") : row.targetLabel
    }

    private func row(_ row: BlockedRow) -> some View {
        // The button goes below the name once both do not fit beside each other.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.sm)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        return layout {
            if let person = member(row) {
                Button { visited = person } label: { identity(row) }.buttonStyle(.pressable)
            } else {
                identity(row)
            }
            OnvoButton(tr("profile.unblock"), kind: .secondary, size: .small) { asked = row }
                .accessibilityLabel(tr("profile.unblock") + ", " + name(row))
        }
        .padding(.vertical, OnvoSpacing.sm)
        .transition(.opacity)
    }

    private func identity(_ row: BlockedRow) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            if row.isGuest {
                GuestAvatar(size: 44)
            } else {
                Avatar(url: row.isDeleted ? nil : row.targetAvatarUrl, name: name(row), size: 44)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name(row)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                if !row.isDeleted, let handle = row.targetHandle {
                    Text(verbatim: OnvoFormat.leftToRight(handle)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                if let date = row.createdAt.flatMap(RelativeTime.date(from:)) {
                    Text(tr("settings.blocked.since", ["date": OnvoFormat.date(date)]))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func member(_ row: BlockedRow) -> Author? {
        guard !row.isGuest, !row.isDeleted, let id = row.targetUserId, let handle = row.targetHandle, handle.hasPrefix("@") else { return nil }
        return Author(id: id, username: String(handle.dropFirst()), displayName: row.targetLabel, avatarUrl: row.targetAvatarUrl)
    }

    private func unblock(_ row: BlockedRow) {
        Task {
            guard await settings.run({ try await list.unblock(row) }, failure: "settings.blocked.unblockError") else { return }
            if let id = row.targetUserId { people.learn(id, follow: .none, isBlocked: false, since: people.moment) }
            app.relationshipsChanged()
            toasts.success(tr("settings.blocked.unblocked", ["name": name(row)]))
        }
    }
}

#if DEBUG
#Preview("Blocked accounts") { NavigationStack { BlockedAccountsView(list: BlockedAccounts(api: AppModel().api)) }.previewsApp() }
#endif
