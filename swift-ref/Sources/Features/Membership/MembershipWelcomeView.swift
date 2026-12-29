import SwiftUI

/// Greets a member once after a first activation.
struct MembershipWelcomeView: View {
    enum Next { case rooms, back, plan, login }

    let tier: Membership
    /// The plans were opened from a locked feature, which is open now.
    let returns: Bool
    let isRaised: Bool
    let onNext: (Next) -> Void

    @Environment(AppModel.self) private var app
    @Environment(SettingsStore.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isTitleFocused: Bool
    @State private var hasLanded = false
    @Environment(\.colorScheme) private var scheme

    static func title(_ tier: Membership) -> String {
        tr(tier == .creator ? "membership.welcome.creatorTitle" : "membership.welcome.title")
    }

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                VStack(spacing: 0) {
                    PlanHero(art: tier.seal, title: Self.title(tier), text: text, topInset: screen.safeAreaInsets.top,
                             isSealed: hasLanded || reduceMotion, surface: isRaised ? OnvoColor.sheet : OnvoColor.canvas)
                        .accessibilityFocused($isTitleFocused)
                    VStack(spacing: OnvoSpacing.section) {
                        // The purchase opened the account. A way to sign in is an offer, never a condition.
                        if app.needsLogin {
                            InfoNote(tr("membership.guest.more"), icon: .key, tone: .highlight, actionTitle: tr("membership.guest.addLogin")) { onNext(.login) }
                        }
                        if !app.isMember {
                            EmptyView()
                        } else if tier == .creator {
                            CreatorBadgePicker(isRaised: isRaised)
                        } else {
                            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                                row(.waveform, "membership.welcome.voice")
                                row(.checkDouble, "membership.welcome.receipts")
                                row(.link, "membership.welcome.link")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(OnvoSpacing.lg + 4)
                            .cardSurface(isRaised: isRaised)
                        }
                        VStack(spacing: OnvoSpacing.sm) {
                            OnvoButton(tr(returns || !app.isMember ? "membership.welcome.continue" : "membership.welcome.rooms"), size: .large, fullWidth: true) {
                                onNext(returns || !app.isMember ? .back : .rooms)
                            }
                            if app.isMember {
                                OnvoButton(tr("membership.welcome.plan"), kind: .plain, fullWidth: true) { onNext(.plan) }
                            }
                        }
                    }
                    .padding(.horizontal, OnvoSpacing.page)
                    .readableWidth(560)
                }
                .padding(.bottom, OnvoSpacing.xl)
            }
            .ignoresSafeArea(.container, edges: .top)
            .scrollBounceBehavior(.basedOnSize)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(scheme, for: .navigationBar)
        .task {
            // The seal lands on the face once the page is there.
            try? await Task.sleep(for: .milliseconds(350))
            withOnvoAnimation(OnvoMotion.pop) { hasLanded = true }
            if tier == .creator, app.isMember { await settings.load() }
            // VoiceOver takes the focus only once the page has settled.
            try? await Task.sleep(for: .milliseconds(500))
            isTitleFocused = true
        }
    }

    private var text: String {
        // Paid, and the server did not answer yet.
        if !app.isMember { return tr("membership.guest.later") }
        if tier == .creator { return tr("membership.welcome.creatorBody") }
        guard !app.needsLogin, let user = app.status?.user, let name = user.displayName ?? user.username else { return tr("membership.welcome.bodyNoName") }
        return tr("membership.welcome.body", ["name": name])
    }

    private func row(_ icon: OnvoIcon, _ key: String) -> some View {
        HStack(spacing: 14) {
            Icon(icon, size: 22).foregroundStyle(OnvoColor.accent).frame(minWidth: 26)
            Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
