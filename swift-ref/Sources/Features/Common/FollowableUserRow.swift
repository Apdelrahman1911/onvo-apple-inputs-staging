import SwiftUI

struct FollowableUserRow: View {
    @Environment(AppModel.self) private var model
    let user: Author

    var body: some View {
        UserRow(user: user) {
            if user.id != model.status?.user.id {
                InlineFollow(user: user)
            }
        }
    }
}

/// Horizontal "Who to follow" carousel injected into the timeline (web splices
/// suggestions at feed position 3).
struct SuggestedCarousel: View {
    @Environment(AppModel.self) private var model
    @State private var users: [Author] = []

    var body: some View {
        Group {
            if !users.isEmpty {
                VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                    Text(tr("search.suggested")).font(.subheadline.weight(.semibold))
                        .padding(.horizontal, OnvoSpacing.xs)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: OnvoSpacing.md) {
                            ForEach(users) { user in card(user) }
                        }
                    }
                }
                .padding(OnvoSpacing.md)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous))
            }
        }
        .task { if users.isEmpty { users = (try? await model.api.users.suggested(limit: 10)) ?? [] } }
    }

    private func card(_ user: Author) -> some View {
        VStack(spacing: 6) {
            NavigationLink(value: Route.profile(username: user.username)) {
                VStack(spacing: 6) {
                    Avatar(url: user.avatarUrl, name: user.name, size: 56)
                    Text(user.name).font(.caption.weight(.semibold)).lineLimit(1)
                    Text("@\(user.username)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            InlineFollow(user: user)
        }
        .frame(width: 120)
        .padding(OnvoSpacing.sm)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
    }
}

/// Search, suggestions and people lists share confirmed follow state.
private struct InlineFollow: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    let user: Author
    @State private var following: Bool
    @State private var requested: Bool
    @State private var working = false

    init(user: Author) {
        self.user = user
        _following = State(initialValue: user.isFollowing == true)
        _requested = State(initialValue: user.followRequested == true)
    }

    var body: some View {
        FollowButton(isFollowing: following, requested: requested) {
            guard !working else { return }
            working = true
            Task {
                defer { working = false }
                do {
                    let result = try await model.api.follow.setFollowing(!following && !requested, target: user.id)
                    following = result.following
                    requested = result.requested == true
                    model.relationshipsChanged()
                } catch {
                    toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
                }
            }
        }
        .disabled(working)
        .accessibilityHint(requested ? tr("privacy.cancel") : "")
        .onChange(of: user) { _, value in
            guard !working else { return }
            following = value.isFollowing == true
            requested = value.followRequested == true
        }
    }
}
