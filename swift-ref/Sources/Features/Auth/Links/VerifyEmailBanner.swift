import SwiftUI

/// Asks to confirm the mail address, at the top of Home. "Later" hides it for a week.
struct VerifyEmailBanner: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Counts answers, because the date of "Later" is not observed.
    @State private var isHidden = false

    var body: some View {
        ZStack {
            if isShown { card.transition(.move(edge: .top).combined(with: .opacity)) }
        }
        .frame(maxWidth: .infinity)
        .background(OnvoColor.canvas)
        .onvoAnimation(value: isShown)
        // Only the settings know whether there is an address at all.
        .task(id: app.status?.user.id) {
            isHidden = false
            if isWaiting, settings.info.value == nil { await settings.load() }
        }
    }

    private var isWaiting: Bool {
        guard app.isMember, let user = app.status?.user, !user.emailVerified else { return false }
        return !isHidden && EmailReminder().isDue(account: user.id)
    }

    private var isShown: Bool {
        guard isWaiting, router.tab == .home, router.stacks[.home]?.path.isEmpty == true,
              let account = settings.info.value?.user else { return false }
        return account.email?.isEmpty == false && !account.emailVerified
    }

    private var card: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            if !typeSize.isAccessibilitySize {
                Icon(.mail, filled: true, size: 22)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.accent)
                    .frame(width: 44, height: 44)
                    .background(OnvoColor.accentSoft, in: Circle())
            }
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("verifyBanner.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(tr("verifyBanner.text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: OnvoSpacing.sm) { buttons }
                    VStack(alignment: .leading, spacing: OnvoSpacing.sm) { buttons }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(OnvoSpacing.lg)
        .cardSurface()
        .readableWidth()
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.sm)
    }

    @ViewBuilder
    private var buttons: some View {
        OnvoButton(tr("verifyBanner.resend"), kind: .inverse, size: .small) {
            // The mail is on its way. Asking again would only be in the way.
            if await VerificationMail.send(app) { postpone() }
        }
        OnvoButton(tr("verifyBanner.later"), kind: .plain, size: .small, action: postpone)
    }

    private func postpone() {
        if let account = app.status?.user.id { EmailReminder().postpone(account: account) }
        isHidden = true
    }
}
