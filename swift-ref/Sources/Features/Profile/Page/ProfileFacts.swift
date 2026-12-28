import SwiftUI

/// Where else this person is.
struct ProfileLinks: View {
    let links: [ProfileLink]

    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @Environment(\.isOnGlow) private var isOnGlow

    var body: some View {
        // Whatever is stored is shown to everybody, so only real addresses pass.
        let shown = links.filter { $0.destination != nil }
        if !shown.isEmpty {
            FlowLayout(spacing: 10, lineSpacing: 8, alignment: .center) {
                ForEach(shown) { link in
                    if let destination = link.destination { button(link, destination) }
                }
            }
            // Logos keep their order in Arabic.
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tr("profile.links"))
        }
    }

    private func button(_ link: ProfileLink, _ destination: URL) -> some View {
        Button {
            if destination.scheme?.lowercased() == "mailto" { openURL(destination) } else { router.present(.page(destination)) }
        } label: {
            SocialMark(link.type, size: 25)
                .foregroundStyle(OnvoColor.text)
                .frame(width: 46, height: 46)
                .background(isOnGlow ? OnvoColor.glowFill : OnvoColor.plainFill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(link.type.label)
        .accessibilityAddTraits(.isLink)
    }
}

/// The face between Followers and Following. Large text puts the numbers below it. There is no number of
/// posts: the server's is not one.
struct ProfileCounts<Face: View>: View {
    /// Nil while it loads.
    let profile: Profile?
    @ViewBuilder let face: () -> Face
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: OnvoSpacing.md) {
                face()
                if !items.isEmpty { StatStrip(items: items, isProminent: true) }
            }
        } else {
            HStack(spacing: OnvoSpacing.xs) {
                side(items.first)
                face()
                side(items.last)
            }
            .frame(maxWidth: 440)
            .onvoAnimation(OnvoMotion.control, value: profile?.counts.followers)
        }
    }

    /// Both sides are there from the start, so the face stays in the middle.
    private func side(_ item: StatStrip.Item?) -> some View {
        ZStack {
            Color.clear.frame(height: OnvoSize.touch)
            if let item { StatCell(item: item, isProminent: true) }
        }
        // Next to the lower half of the face, where the art has faded.
        .offset(y: 26)
    }

    private var items: [StatStrip.Item] {
        guard let profile, profile.access != .blocked else { return [] }
        return [
            people("followers", profile.counts.followers, tr("profile.followersLabel"), .followers(username: profile.username)),
            people("following", profile.counts.following, tr("profile.followingLabel"), .following(username: profile.username)),
        ]
    }

    /// The numbers of a private account are public, its lists are not.
    private func people(_ id: String, _ count: Int, _ label: String, _ list: Route.PeopleList) -> StatStrip.Item {
        let open: () -> Void = { [router] in router.asMember(.follow) { router.open(.people(list)) } }
        return .init(id: id, value: .text(OnvoFormat.compact(count)), label: label,
                     spoken: "\(OnvoFormat.grouped(count)) \(label)", action: profile?.access == .open ? open : nil)
    }
}
