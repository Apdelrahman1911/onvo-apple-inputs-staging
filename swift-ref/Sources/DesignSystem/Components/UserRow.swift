import SwiftUI

/// A tappable user row (search, suggestions, follower/liker lists). Navigates to
/// the profile; an optional trailing accessory (e.g. a follow button) sits
/// outside the link so it stays independently tappable.
struct UserRow<Trailing: View>: View {
    let user: Author
    @ViewBuilder var trailing: () -> Trailing

    init(user: Author, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.user = user
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            NavigationLink(value: Route.profile(username: user.username)) {
                HStack(spacing: OnvoSpacing.md) {
                    Avatar(url: user.avatarUrl, name: user.name, size: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(user.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            if user.isVerified {
                                Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(OnvoColor.verified)
                            }
                        }
                        Text("@\(user.username)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        if let bio = user.bio, !bio.isEmpty {
                            Text(bio).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            trailing()
        }
    }
}

/// A compact glass follow / following toggle.
struct FollowButton: View {
    let isFollowing: Bool
    var requested = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(tr(requested ? "privacy.requested" : (isFollowing ? "search.following" : "search.follow")))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isFollowing ? Color.primary : Color.white)
        }
        .buttonStyle(GlassButtonStyle(variant: isFollowing ? .regular : .tinted(OnvoColor.brand),
                                      paddingH: 16, paddingV: 8))
    }
}
