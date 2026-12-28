import SwiftUI

/// Somebody who asks to follow, with the two answers.
struct FollowRequestRow: View {
    let person: Author
    let requests: FollowRequestsModel
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(Relationships.self) private var relationships
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // The buttons go below a name that would not fit beside them.
        ViewThatFits(in: .horizontal) {
            if !textSize.isAccessibilitySize {
                HStack(spacing: OnvoSpacing.md) {
                    identity
                    Spacer(minLength: OnvoSpacing.sm)
                    buttons
                }
                .frame(maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: 10) {
                identity
                buttons
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }

    private var identity: some View {
        Button { router.open(Route.profile(person)) } label: {
            HStack(spacing: OnvoSpacing.md) {
                Avatar(url: person.avatarUrl, name: person.name, size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    MemberName(person.name, badges: person.badgeMarks, style: .callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(verbatim: OnvoFormat.leftToRight("@\(person.username)")).onvoFont(.label, weight: .regular)
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                .lineLimit(1, large: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        HStack(spacing: OnvoSpacing.sm) {
            OnvoButton(tr("privacy.approve"), size: .small) { answer(true) }
            OnvoButton(tr("privacy.decline"), kind: .secondary, size: .small) { answer(false) }
        }
        .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: true)
    }

    private func answer(_ approve: Bool) {
        Haptics.play(.tap)
        Task {
            let outcome = await requests.answer(person, approve: approve) { change in
                model.updateRequestCount(max(0, (model.status?.counts.pendingFollowRequests ?? 0) + change))
            }
            switch outcome {
            case .done:
                guard approve else { return }
                model.relationshipsChanged()
                relationships.ownProfileChanged()
            case .gone: model.toasts.info(tr("alerts.requests.gone"))
            case .failed: model.toasts.error(tr("toast.networkError"))
            }
        }
    }
}
