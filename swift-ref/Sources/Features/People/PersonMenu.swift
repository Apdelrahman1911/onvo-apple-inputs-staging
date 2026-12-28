import SwiftUI

extension View {
    /// What a long press on a person offers in every list.
    ///
    /// - Parameter leave: closes the sheet the list is in, before another page opens.
    func personMenu(_ person: Author, leave: @escaping () -> Void = {}) -> some View {
        modifier(PersonMenu(person: person, leave: leave))
    }
}

private struct PersonMenu: ViewModifier {
    let person: Author
    let leave: () -> Void
    @Environment(AppRouter.self) private var router
    @State private var blocking: Author?
    @State private var leaving: Author?
    @State private var isReporting = false
    private var people = PeopleActions()

    init(person: Author, leave: @escaping () -> Void) {
        self.person = person
        self.leave = leave
    }

    func body(content: Content) -> some View {
        content
            .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.lg))
            .contextMenu { items }
            .confirmsBlock($blocking)
            .confirmsUnfollow($leaving)
            // On top of the list, which can be a sheet itself.
            .sheet(isPresented: $isReporting) { ReportSheet(target: ReportTarget(kind: .user, id: person.id)) }
    }

    @ViewBuilder
    private var items: some View {
        let isOther = people.viewer != nil && person.id != people.viewer
        let isBlocked = people.isBlocked(person)
        if isOther, !isBlocked {
            follow
            Button {
                leave()
                router.open(.direct(ChatPeer(handle: person.username, author: person)))
            } label: { Label(tr("dm.message"), onvo: .chat) }
        }
        ShareLink(item: ProfileAddress.url(person.username, site: OnvoConfig.webBaseURL)) {
            Label(tr("profile.share"), onvo: .share)
        }
        if isOther {
            Divider()
            if isBlocked {
                Button { Task { await people.setBlocked(false, person) } } label: { Label(tr("profile.unblock"), onvo: .hand) }
            } else {
                DangerButton(tr("profile.block"), onvo: .ban) { blocking = person }
            }
            DangerButton(tr("profile.report"), onvo: .flag) { isReporting = true }
        } else if people.viewer == nil {
            Divider()
            // The server takes reports from accounts only, so a guest signs in first.
            DangerButton(tr("profile.report"), onvo: .flag) {
                router.asMember(.general) { [router] in router.present(.report(ReportTarget(kind: .user, id: person.id))) }
            }
        }
    }

    @ViewBuilder
    private var follow: some View {
        switch people.state(person) {
        case .none:
            Button { change(true) } label: { Label(tr("profile.follow.follow"), onvo: .personPlus) }
        case .requested:
            Button { change(false) } label: { Label(tr("privacy.cancel"), onvo: .personMinus) }
        case .following:
            Button { if person.isPrivate == true { leaving = person } else { change(false) } } label: {
                Label(tr("profile.unfollow.action"), onvo: .personMinus)
            }
        }
    }

    private func change(_ follow: Bool) {
        Haptics.play(.tap)
        Task { await people.setFollowing(follow, person) }
    }
}
