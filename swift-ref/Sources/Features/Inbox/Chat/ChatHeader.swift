import SwiftUI

/// The way from a chat to the person or the group. Their name is the title of the bar.
struct ChatFace: View {
    let chat: ChatModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        if chat.person != nil || chat.group != nil {
            Button(action: open) { picture }
                .accessibilityLabel(tr(chat.isDirect ? "shell.viewProfile" : "inbox.group.members"))
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let person = chat.person {
            Avatar(url: person.avatarUrl, name: person.name, size: 30)
        } else if let group = chat.group {
            GroupPicture(faces: group.members.prefix(2).map { $0.avatarUrl ?? "" }, size: 30)
        }
    }

    private func open() {
        if let person = chat.person { router.open(.profile(person)) }
        if case .group(let id) = chat.chat { router.open(.groupInfo(id: id)) }
    }
}

/// Everything about the chat that is not a message.
struct ChatMenu: View {
    let chat: ChatModel
    let onTheme: () -> Void
    let onBlock: () -> Void
    let onAdd: () -> Void
    let onLeave: () -> Void
    @Environment(AppRouter.self) private var router
    @Environment(Relationships.self) private var relationships
    private var people = PeopleActions()

    init(chat: ChatModel, onTheme: @escaping () -> Void, onBlock: @escaping () -> Void, onAdd: @escaping () -> Void, onLeave: @escaping () -> Void) {
        self.chat = chat
        self.onTheme = onTheme
        self.onBlock = onBlock
        self.onAdd = onAdd
        self.onLeave = onLeave
    }

    var body: some View {
        Menu {
            if case .group(let id) = chat.chat { group(id) } else { direct }
        } label: {
            Label(tr("inbox.list.options"), onvo: .more)
        }
    }

    @ViewBuilder
    private var direct: some View {
        // The server can only mute a chat that has messages.
        if !chat.isEmpty, !chat.isGone {
            theme
            mute
        }
        Button { router.open(Route.settings(.inbox)) } label: { Label(tr("settings.inboxPrefs.title"), onvo: .sliders) }
        if let person = chat.person, !chat.isGone {
            Section {
                Button { router.present(.report(ReportTarget(kind: .user, id: person.id))) } label: {
                    Label(tr("inbox.report"), onvo: .flag)
                }
                if chat.isBlocked {
                    Button { Task { await people.setBlocked(false, person) } } label: { Label(tr("profile.unblock"), onvo: .ban) }
                } else {
                    DangerButton(tr("postMenu.block", ["username": person.username]), onvo: .ban, action: onBlock)
                }
            }
        }
    }

    @ViewBuilder
    private func group(_ id: String) -> some View {
        theme
        mute
        Button { router.open(.groupInfo(id: id)) } label: { Label(tr("inbox.group.members"), onvo: .people) }
        if chat.canAdd { Button(action: onAdd) { Label(tr("inbox.group.add"), onvo: .personPlus) } }
        Section {
            DangerButton(tr("inbox.group.leave"), onvo: .signOut, action: onLeave)
        }
    }

    private var theme: some View {
        Button(action: onTheme) { Label(tr("inbox.theme.title"), onvo: .palette) }
    }

    private var mute: some View {
        Button { Task { await chat.setMuted(!chat.isMuted) } } label: {
            Label(tr(chat.isMuted ? "inbox.row.unmute" : "inbox.row.mute"), onvo: chat.isMuted ? .bell : .bellOff)
        }
    }
}

extension ChatModel {
    /// Below the name of a group in the bar.
    var barDetail: String? { group.map { tr("inbox.group.memberCount", count: $0.members.count) } }

    /// Only the owner adds people, up to the limit.
    var canAdd: Bool { isOwner && (group?.members.count ?? 0) < ChatGroup.maxMembers }

    var leaving: InboxModel.Leaving {
        guard isOwner else { return .member }
        return others.isEmpty ? .last : .owner
    }
}
