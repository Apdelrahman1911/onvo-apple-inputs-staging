import SwiftUI

/// Who this is, and the address to give away. The one card of the page that is about a person.
struct SettingsHero: View {
    let user: Status.User?
    /// Newer than the session right after a change of the name.
    let saved: SettingsInfo.User?
    @Environment(AppRouter.self) private var router
    @Environment(MembershipStore.self) private var membership

    private var username: String? { saved?.username ?? user?.username }
    private var name: String {
        [saved?.displayName ?? user?.displayName, username].compactMap { $0 }.first { !$0.isEmpty } ?? ""
    }
    private var badges: [BadgeMark] {
        let badge = membership.isCreator ? "creator" : membership.hasPlus ? "plus" : nil
        return Author(id: user?.id ?? "", username: username ?? "", displayName: name, isVerified: user?.isVerified ?? false,
                      membershipBadge: badge).badgeMarks
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            NavigationLink(value: Route.settings(.profile)) { person }
                .buttonStyle(.pressable)
                .accessibilityHint(tr("profile.editShort"))
            actions
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.top, OnvoSpacing.xl)
        .padding(.bottom, OnvoSpacing.lg)
        .frame(maxWidth: .infinity)
        .cardSurface(radius: PageEdge.radius)
    }

    private var person: some View {
        VStack(spacing: OnvoSpacing.md) {
            Avatar(url: saved?.avatarUrl ?? user?.avatarUrl, name: name, size: 96)
            VStack(spacing: 2) {
                MemberName(name, badges: badges, style: .largeTitle, wraps: true).foregroundStyle(OnvoColor.text)
                if let username {
                    Text(verbatim: OnvoFormat.leftToRight("@" + username)).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Next to each other, or below each other where the words need the width.
    private var actions: some View {
        EvenRow {
            OnvoButton(tr("profile.editShort"), icon: .pencil, kind: .onGlow, fullWidth: true) { router.open(Route.settings(.profile)) }
            if let username, !username.isEmpty {
                OnvoButton(tr("mylink.title"), icon: .qrCode, kind: .onGlow, fullWidth: true) { router.present(.myLink) }
            } else {
                OnvoButton(tr("mylink.chooseUsername"), icon: .link, kind: .onGlow, fullWidth: true) { router.open(Route.settings(.account)) }
            }
        }
    }
}
