import SwiftUI

/// Where the plan of this member is managed. What it is and until when stands above.
struct CurrentPlan: View {
    @Environment(MembershipStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    /// Who bills it: apple, stripe or gift.
    let provider: String?
    let openBilling: () -> Void

    var body: some View { actions.frame(maxWidth: .infinity) }

    static func billing(_ status: MembershipStatus) -> String {
        switch status.provider {
        case "apple": tr("membership.state.billedApple")
        case "stripe": tr("membership.state.billedWeb") + "\n" + tr("membership.state.billedWebHint")
        case "gift": tr("membership.state.billedGift")
        default: tr("membership.state.billedOther")
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch provider {
        case "apple":
            HStack(spacing: OnvoSpacing.sm) {
                OnvoButton(tr("membership.action.manage"), kind: .secondary, task: { await store.openAppStore(toasts) })
                // Only the device that knows the purchase can ask for it back.
                if let transaction = store.renewal?.transaction { more(transaction) }
            }
        case "stripe":
            OnvoButton(tr("membership.action.manage"), kind: .secondary, action: openBilling)
        default:
            EmptyView()
        }
    }

    private func more(_ transaction: UInt64) -> some View {
        Menu {
            Button { refund(transaction) } label: { Label(tr("membership.action.refund"), onvo: .undo) }
        } label: {
            Icon(.more, size: 22)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.text)
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .background(OnvoColor.fill, in: Circle())
        }
        .accessibilityLabel(tr("membership.action.more"))
    }

    private func refund(_ transaction: UInt64) {
        Task {
            do {
                try await store.shop.refund(transaction)
            } catch {
                toasts.error(tr("membership.error.manage"))
            }
        }
    }
}
