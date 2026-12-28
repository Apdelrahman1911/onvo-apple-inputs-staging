import SwiftUI

/// A row with everything that can be done with it: tap, swipes and the menu.
struct NoticeCell: View {
    let notice: AppNotification
    let notices: NotificationsModel
    let preferences: NoticePreferences
    @Environment(AppModel.self) private var model
    @State private var blocking: Author?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: open) { NoticeRow(notice: notice) }.buttonStyle(.plain)
            if notice.kind == .crewInvite, notice.destination != nil, let leader = notice.onlyPerson {
                // Answered right here, without a way through the profile. In line with the words above.
                CrewAnswer(leader: leader, isSmall: true) { Task { await notices.settled(notice) } }
                    .padding(.leading, 42 + OnvoSpacing.md)
                    .padding(.bottom, OnvoSpacing.md)
            }
        }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive, action: remove) { Label(tr("notif.remove"), onvo: .trash) }
                    .tint(OnvoColor.danger)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if notice.state != .read {
                    Button(action: markRead) { Label(tr("alerts.markRead"), onvo: .check) }.tint(OnvoColor.success)
                }
            }
            .contextMenu { menu }
            .confirmsBlock($blocking) { Task { await notices.refresh(notices.filter) } }
    }

    @ViewBuilder
    private var menu: some View {
        if notice.state != .read {
            Button(action: markRead) { Label(tr("alerts.markRead"), onvo: .check) }
        }
        if let post = notice.mutablePost {
            Button { mute(post) } label: { Label(tr("notif.muteSource"), onvo: .bellOff) }
        }
        if let key = notice.preference {
            Button { turnOff(key) } label: { Label(tr("notif.turnOff"), onvo: .bellMinus) }
        }
        Divider()
        if let person = notice.onlyPerson {
            DangerButton(tr("postMenu.block", ["username": person.username]), onvo: .ban) { blocking = person }
        }
        DangerButton(tr("notif.remove"), onvo: .trash, action: remove)
    }

    // MARK: Actions

    private func open() {
        markRead()
        let router = model.router
        switch notice.destination {
        case nil: break
        case .gift(let order, _): router.present(.giftArrival(order))
        case .post(let id, let message): router.open(Route.thread(postId: id, messageId: message))
        case .question(let id): router.open(Route.question(messageId: id))
        case .game(let id, let comment): router.open(Route.game(GameTarget(id: id, focus: .replies(comment: comment))))
        case .story(let id): router.show(story: StoryTarget(id: id, owner: model.status?.user.username, panel: storyPanel))
        case .profile(let username):
            // Several new followers are in the own list, one is a profile. Several invitations are on the page of the crew.
            if notice.onlyPerson == nil, notice.kind == .crewInvite {
                router.open(AppLink.settings(.crew))
            } else if notice.onlyPerson == nil, let own = model.status?.user.username {
                router.open(Route.people(.followers(username: own)))
            } else {
                router.open(Route.profile(username: username))
            }
        }
    }

    private var storyPanel: AppLink.StoryPanel? {
        switch notice.kind {
        case .storyComment: .comments
        case .storyLike, .storyView: .viewers
        default: nil
        }
    }

    private func markRead() {
        Task {
            do { try await notices.markRead(notice) } catch { model.toasts.error(tr("toast.networkError")) }
        }
    }

    private func remove() {
        Haptics.play(.tap)
        Task {
            do {
                try await notices.remove(notice)
                model.toasts.success(tr("notif.removed"))
            } catch {
                model.toasts.error(tr("toast.networkError"))
            }
        }
    }

    private func mute(_ post: String) {
        Task {
            do {
                try await notices.mute(post: post)
                model.toasts.success(tr("notif.mutedSource"))
            } catch {
                model.toasts.error(tr("toast.networkError"))
            }
        }
    }

    private func turnOff(_ key: NotificationPreference) {
        Task {
            do {
                try await preferences.set(key, to: false)
                model.toasts.success(tr("notif.turnedOff"))
            } catch {
                model.toasts.error(tr("toast.networkError"))
            }
        }
    }
}

#if DEBUG
#Preview("Rows") {
    let people = [Author(id: "2", username: "maya", displayName: "Maya Odeh"), Author(id: "3", username: "omar", displayName: "عمر")]
    func notice(_ id: String, _ kind: AppNotification.Kind, _ actors: [Author], isGone: Bool = false) -> AppNotification {
        AppNotification(id: id, kind: kind, state: id == "1" ? .unread : .read, actors: actors, actorCount: actors.count, isGuest: false,
                        destination: isGone ? nil : .post(id: "9", message: nil), targetId: "9", preview: "Night train to Porto",
                        targetMediaUrl: nil, createdAt: "2026-12-24T18:00:00Z")
    }
    return List {
        NoticeRow(notice: notice("1", .like, people))
        NoticeRow(notice: notice("2", .reply, Array(people.prefix(1))))
        NoticeRow(notice: notice("3", .repost, people, isGone: true))
    }
}
#endif
