import SwiftUI

/// Who is in a group, and what can be changed about it.
struct GroupInfoView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(ChatOutbox.self) private var outbox
    @Environment(LiveUpdates.self) private var live
    @State private var chat: ChatModel?

    var body: some View {
        Group {
            if let chat { GroupInfoPage(chat: chat) } else { Color.clear }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(tr("inbox.group.members"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let chat = chat ?? ChatModel(chat: .group(id), viewer: model.status?.user.id, api: model.api, outbox: outbox)
            self.chat = chat
            // The saved copy of the open chat shows at once.
            await chat.loadInfo()
            for await _ in live.changes(of: .groups) { await chat.refresh() }
        }
    }
}

private struct GroupInfoPage: View {
    let chat: ChatModel
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @State private var isAdding = false
    @State private var isLeaving = false
    @State private var removing: Author?
    private var actions = GroupActions()

    init(chat: ChatModel) { self.chat = chat }

    var body: some View {
        content
            .sheet(isPresented: $isAdding) {
                if let group = chat.group { GroupEditorSheet(mode: .add(to: group) { Task { await chat.refresh() } }) }
            }
            .alert(tr("inbox.group.leave"), isPresented: $isLeaving) {
                Button(tr("inbox.group.leave"), role: .destructive) { Task { await actions.leave(chat) } }
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: { Text(GroupActions.warning(chat.leaving)) }
            .alert(tr("inbox.group.remove"), isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, presenting: removing) { person in
                Button(tr("inbox.group.remove"), role: .destructive) { Task { await actions.remove(person, from: chat) } }
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: { Text(tr("inbox.group.removeText", ["username": $0.username])) }
            .onChange(of: chat.notice) {
                guard chat.notice != nil else { return }
                chat.notice = nil
                toasts.error(tr("toast.networkError"))
            }
    }

    @ViewBuilder
    private var content: some View {
        if chat.phase == .gone {
            EmptyState(icon: .lock, title: tr("inbox.group.gone")) {
                OnvoButton(tr("inbox.question.back"), kind: .secondary) { router.leave(chat.chat) }
            }
        } else if let group = chat.group {
            list(group)
        } else if chat.phase == .failed {
            ErrorState(message: tr("inbox.chat.loadFailed")) { Task { await chat.refresh() } }
        } else {
            SkeletonList(6) { SkeletonRow(avatar: 44) }.padding(OnvoSpacing.page).frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func list(_ group: ChatGroup) -> some View {
        List {
            Group {
                head(group)
                settings(group)
                ForEach(group.members) { member($0, of: group) }
                leave
            }
            .listRowInsets(EdgeInsets(top: 0, leading: OnvoSpacing.page, bottom: 0, trailing: OnvoSpacing.page))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .readableWidth()
        .refreshes { await chat.refresh() }
        .onvoAnimation(value: group.members.map(\.id))
    }

    private func head(_ group: ChatGroup) -> some View {
        VStack(spacing: OnvoSpacing.sm) {
            AvatarStack(group.members, max: 4, size: 64)
            Text(verbatim: group.name).onvoFont(.title).foregroundStyle(OnvoColor.text).autoDirection(group.name)
            HStack(spacing: 5) {
                Icon(.lock, size: 15)
                Text(verbatim: tr("inbox.group.private") + " · " + tr("inbox.group.memberCount", count: group.members.count)).onvoFont(.meta)
            }
            .foregroundStyle(OnvoColor.textSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, OnvoSpacing.xl)
        .accessibilityElement(children: .combine)
    }

    private func settings(_ group: ChatGroup) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            GroupedSection {
                ToggleRow(tr("inbox.row.mute"), icon: .bellOff, isOn: Binding { chat.isMuted } set: { muted in Task { await chat.setMuted(muted) } })
                if chat.canAdd {
                    ActionRow(tr("inbox.group.add"), icon: .personPlus) { isAdding = true }
                }
            }
            if chat.isOwner, !chat.canAdd {
                Hint(tr("inbox.group.full", ["max": ChatGroup.maxMembers]), icon: .people)
            }
        }
        .buttonStyle(.borderless)
        .padding(.bottom, OnvoSpacing.lg)
    }

    private func member(_ person: Author, of group: ChatGroup) -> some View {
        let canRemove = chat.isOwner && person.id != chat.viewer
        return PersonRow(person: person, onOpen: { router.open(.profile(person)) }) {
            if person.id == group.ownerId {
                Text(tr("inbox.group.owner"))
                    .onvoFont(.caption, weight: .semibold)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .fixedSize()
            } else if canRemove {
                Menu {
                    DangerButton(tr("inbox.group.remove"), onvo: .personMinus) { removing = person }
                } label: {
                    Icon(.more, size: 20)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(tr("inbox.list.options"))
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if canRemove {
                // Not a destructive role: the row must stay until the question is answered.
                Button { removing = person } label: { Label(tr("inbox.group.remove"), onvo: .personMinus) }
                    .tint(OnvoColor.danger)
            }
        }
    }

    private var leave: some View {
        OnvoButton(tr("inbox.group.leave"), icon: .signOut, kind: .destructive, fullWidth: true) { isLeaving = true }
            .padding(.vertical, OnvoSpacing.xl)
    }
}

#if DEBUG
#Preview("Group members") {
    ChatPreview { GroupInfoPage(chat: $0) }
}
#endif
