import SwiftUI

/// "Kenji Works invited you to their crew", on their profile and in the settings, with both answers.
struct CrewOffer: View {
    let leader: Author
    let onAnswer: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            HStack(spacing: OnvoSpacing.md) {
                Avatar(url: leader.avatarUrl, name: leader.name, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("crew.offer", ["name": leader.name])).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(tr("crew.offer.note")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            CrewAnswer(leader: leader, onAnswer: onAnswer)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .cardSurface()
    }
}

/// "Join" and "No, thanks", wherever an invitation into a crew is shown. Without Plus the first one leads to it.
struct CrewAnswer: View {
    let leader: Author
    /// For a row of a list.
    var isSmall = false
    let onAnswer: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership
    @State private var isBusy = false
    @State private var showsPlans = false
    /// They tapped "Join" and went to get Plus first.
    @State private var wantsIn = false

    private var hasPlus: Bool { membership.hasPlus || app.status?.user.plusActive == true }

    var body: some View {
        HStack(spacing: OnvoSpacing.sm) {
            OnvoButton(tr("crew.join"), size: isSmall ? .small : .regular, fullWidth: !isSmall, isLoading: isBusy) { join() }
            OnvoButton(tr("crew.decline"), kind: .secondary, size: isSmall ? .small : .regular, fullWidth: !isSmall) {
                answer { try await app.api.crew.decline(leader.id) }
            }
        }
        .disabled(isBusy)
        // The logo of a crew needs a plan on both sides. That of a business that ONVO has confirmed does not.
        .plansSheet(isPresented: $showsPlans, focus: MembershipFocus(plan: .plus, topic: nil))
        .onChange(of: hasPlus) { if hasPlus, wantsIn { join() } }
    }

    private func join() {
        guard hasPlus || leader.isBusiness else {
            wantsIn = true
            showsPlans = true
            return
        }
        wantsIn = false
        answer {
            try await app.api.crew.join(leader.id)
            app.toasts.success(tr("crew.joined", ["name": leader.name]))
        }
    }

    private func answer(_ request: @escaping () async throws -> Void) {
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await request()
                Haptics.play(.success)
                await app.refreshStatus()
                onAnswer()
            } catch {
                guard let error = APIError.shown(error) else { return }
                if error.httpStatus == 403 { return showsPlans = true }
                Haptics.play(.failure)
                let isGone = error.httpStatus == 404 || error.httpStatus == 409
                app.toasts.error(tr(isGone ? "crew.offer.gone" : "inbox.message.failed"))
                if isGone { onAnswer() }
            }
        }
    }
}
