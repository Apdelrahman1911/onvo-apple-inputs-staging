import SwiftUI

/// The feed when nobody has posted anything yet.
struct FirstPostInvitation: View {
    @Environment(AppRouter.self) private var router
    @State private var showsGuide = false

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            EmptyState(art: .timeline, title: tr("feed.empty.first.title"), message: tr("feed.empty.first.text")) {
                VStack(spacing: OnvoSpacing.sm) {
                    OnvoButton(tr("feed.empty.first.write"), icon: .compose) {
                        router.asMember(.post) { router.present(.compose(ComposeDraft())) }
                    }
                    if router.isMember() {
                        ShareGameButton(icon: .games, title: tr("feed.empty.first.game"), allowsRooms: true, look: .words)
                    }
                }
            }
            guide
        }
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withOnvoAnimation { showsGuide.toggle() } } label: {
                HStack {
                    Text(tr("feed.guide.title")).onvoFont(.label)
                    Spacer(minLength: OnvoSpacing.sm)
                    Icon(.chevronDown, size: 18).rotationEffect(.degrees(showsGuide ? 180 : 0))
                }
                .foregroundStyle(OnvoColor.text)
                .frame(minHeight: OnvoSize.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityAddTraits(showsGuide ? .isSelected : [])
            if showsGuide {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    line(.image, "feed.guide.photo")
                    line(.games, "feed.guide.game")
                    line(.door, "feed.guide.room")
                }
                .padding(.vertical, OnvoSpacing.sm)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, 6)
        .cardSurface()
    }

    private func line(_ icon: OnvoIcon, _ text: String) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            Icon(icon, size: 20, relativeTo: .footnote).foregroundStyle(OnvoColor.accent)
            Text(tr(text)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
