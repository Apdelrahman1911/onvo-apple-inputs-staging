import SwiftUI

/// Following, blocking and removing people from any screen, with the words for what went wrong.
///
///     private var people = PeopleActions()
///     OnvoButton(…) { people.follow(author, true) }
@MainActor
struct PeopleActions: DynamicProperty {
    @Environment(AppModel.self) private var model
    @Environment(Relationships.self) private var relationships
    @Environment(\.postChanges) private var posts

    var viewer: String? { model.status?.user.id }

    func state(_ person: Author) -> FollowState { relationships.follow(person.id, loaded: person.follow) }
    func isBlocked(_ person: Author) -> Bool { relationships.isBlocked(person.id) }
    func isBusy(_ person: Author) -> Bool { relationships.isBusy(person.id) }

    /// Only for members: ask with `router.asMember` first.
    @discardableResult
    func setFollowing(_ follow: Bool, _ person: Author) async -> Relationships.Outcome {
        let isPrivate = person.isPrivate ?? false
        let outcome = await relationships.setFollowing(follow, user: person.id, loaded: person.follow, isPrivate: isPrivate)
        switch outcome {
        case .done:
            model.relationshipsChanged()
            // The posts of a private account are for its followers only.
            if !follow && isPrivate { posts?.post(.removedAuthor(userID: person.id)) }
        case .unavailable: model.toasts.error(tr("profile.follow.unavailable"))
        case .failed, .gone: model.toasts.error(tr("toast.networkError"))
        case .busy, .cancelled: break
        }
        return outcome
    }

    @discardableResult
    func setBlocked(_ block: Bool, _ person: Author) async -> Relationships.Outcome {
        let outcome = await relationships.setBlocked(block, user: person.id)
        switch outcome {
        case .done:
            model.relationshipsChanged()
            // Game lists leave the games of this person out, or show them again.
            Task { [games = model.session.games] in await games.loadBlocked() }
            if block {
                posts?.post(.removedAuthor(userID: person.id))
                model.toasts.success(tr("postMenu.blocked", ["username": person.username]))
            }
        case .busy, .cancelled: break
        case .unavailable, .gone, .failed: model.toasts.error(tr("settings.account.actionError"))
        }
        return outcome
    }

    func removeFollower(_ person: Author) async {
        switch await relationships.removeFollower(person.id) {
        case .done:
            relationships.ownProfileChanged()
            model.toasts.success(tr("people.removed", ["username": person.username]))
        case .busy, .cancelled: break
        case .unavailable, .gone, .failed: model.toasts.error(tr("toast.networkError"))
        }
    }
}

extension View {
    /// Asks before blocking the person in `person`.
    func confirmsBlock(_ person: Binding<Author?>, then done: @escaping () -> Void = {}) -> some View {
        modifier(BlockConfirmation(person: person, done: done))
    }

    /// Asks before unfollowing a private account, because coming back needs an approval.
    func confirmsUnfollow(_ person: Binding<Author?>) -> some View {
        modifier(UnfollowConfirmation(person: person))
    }

    /// Asks before taking somebody out of the own followers.
    func confirmsRemovingFollower(_ person: Binding<Author?>) -> some View {
        modifier(RemoveFollowerConfirmation(person: person))
    }
}

private extension Binding where Value == Author? {
    /// Alerts are switched with a flag.
    var isSet: Binding<Bool> {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}

private struct BlockConfirmation: ViewModifier {
    @Binding var person: Author?
    let done: () -> Void
    private var actions = PeopleActions()

    init(person: Binding<Author?>, done: @escaping () -> Void) {
        _person = person
        self.done = done
    }

    func body(content: Content) -> some View {
        content.alert(tr("confirm.blockTitle", ["username": person?.username ?? ""]), isPresented: $person.isSet,
                      presenting: person) { person in
            Button(tr("confirm.block"), role: .destructive) {
                Task { if await actions.setBlocked(true, person) == .done { done() } }
            }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("confirm.blockBody"))
        }
    }
}

private struct UnfollowConfirmation: ViewModifier {
    @Binding var person: Author?
    private var actions = PeopleActions()

    init(person: Binding<Author?>) { _person = person }

    func body(content: Content) -> some View {
        content.alert(tr("profile.unfollow.title", ["username": person?.username ?? ""]), isPresented: $person.isSet,
                      presenting: person) { person in
            Button(tr("profile.unfollow.action"), role: .destructive) {
                Task { await actions.setFollowing(false, person) }
            }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("profile.unfollow.text"))
        }
    }
}

private struct RemoveFollowerConfirmation: ViewModifier {
    @Binding var person: Author?
    private var actions = PeopleActions()

    init(person: Binding<Author?>) { _person = person }

    func body(content: Content) -> some View {
        content.alert(tr("privacy.removeTitle", ["username": person?.username ?? ""]), isPresented: $person.isSet,
                      presenting: person) { person in
            Button(tr("privacy.remove"), role: .destructive) { Task { await actions.removeFollower(person) } }
            Button(tr("confirm.cancel"), role: .cancel) {}
        }
    }
}
