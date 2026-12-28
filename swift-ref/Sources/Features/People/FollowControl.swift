import SwiftUI

/// The one button for how the viewer stands to a person: Follow, Requested, Following or
/// Unblock. The viewer sees "You" instead, and a guest signs in first.
struct FollowControl: View {
    enum Style {
        /// Many below each other, so none of them shouts.
        case row
        /// The main button of a profile, as wide as its share of the line.
        case profile
    }

    let person: Author
    var style = Style.row
    /// Runs after a new follow or request, not after taking one back.
    var onFollow: () -> Void = {}
    /// The account does not exist any more.
    var onGone: () -> Void = {}

    @Environment(AppRouter.self) private var router
    @State private var leaving: Author?
    private var people = PeopleActions()

    init(_ person: Author, style: Style = .row, onFollow: @escaping () -> Void = {},
         onGone: @escaping () -> Void = {}) {
        self.person = person
        self.style = style
        self.onFollow = onFollow
        self.onGone = onGone
    }

    var body: some View {
        if person.id == people.viewer {
            Text(tr("people.you")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
        } else if people.isBlocked(person) {
            button(tr("profile.unblock"), kind: .secondary) { Task { await people.setBlocked(false, person) } }
        } else {
            follow(people.state(person)).confirmsUnfollow($leaving)
        }
    }

    @ViewBuilder
    private func follow(_ state: FollowState) -> some View {
        switch state {
        case .none:
            button(tr("profile.follow.follow"), icon: .plus, kind: style == .row ? .inverse : .primary) {
                router.asMember(.follow) { change(true) }
            }
        case .requested:
            button(tr("profile.follow.requested"), icon: style == .row ? nil : .clock, kind: quiet) { change(false) }
                .accessibilityHint(tr("privacy.cancel"))
        case .following:
            button(tr("profile.follow.following"), icon: style == .row ? nil : .check, kind: quiet) {
                if person.isPrivate == true { leaving = person } else { change(false) }
            }
            .accessibilityAddTraits(.isSelected)
        }
    }

    /// A profile has the colors of its art behind the buttons.
    private var quiet: OnvoButtonStyle.Kind { style == .row ? .secondary : .onGlow }

    private func change(_ follow: Bool) {
        Haptics.play(.tap)
        Task {
            switch await people.setFollowing(follow, person) {
            case .done: if follow { onFollow() }
            case .gone: onGone()
            case .busy, .unavailable, .failed, .cancelled: break
            }
        }
    }

    private func button(_ title: String, icon: OnvoIcon? = nil, kind: OnvoButtonStyle.Kind,
                        action: @escaping () -> Void) -> some View {
        OnvoButton(title, icon: icon, kind: kind, size: style == .row ? .small : .regular,
                   fullWidth: style == .profile, action: action)
            .onvoAnimation(OnvoMotion.control, value: title)
            // Twenty of these on one screen need to say whom they are about.
            .accessibilityLabel(style == .row ? "\(title), \(person.name)" : title)
    }
}
