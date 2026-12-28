import SwiftUI

/// The one lemon button and, right below it, what it costs and that it renews.
struct PurchaseBar: View {
    @Environment(MembershipStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router
    let focus: MembershipFocus?
    let offer: PlanOffer?
    /// The page below the bar. The price has to be read, so nothing shows through behind it.
    let surface: Color?

    private var isOnline: Bool { NetworkStatus.shared.isOnline }
    private var isBuying: Bool { store.activity == .buying }

    var body: some View {
        VStack(spacing: 10) {
            OnvoButton(title, size: .large, fullWidth: true, isLoading: isBuying, action: act)
                .disabled(!store.isGuest && !canBuy)
            Text(line)
                .onvoFont(.caption)
                .foregroundStyle(OnvoColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                // The terms are heard before the button that accepts them.
                .accessibilitySortPriority(1)
        }
        .frame(maxWidth: .infinity)
        .background {
            if let surface {
                LinearGradient(stops: [.init(color: surface.opacity(0), location: 0), .init(color: surface.opacity(0.94), location: 0.34),
                                       .init(color: surface, location: 0.5)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -28)
                    .padding(.horizontal, -OnvoSpacing.xxl)
                    .padding(.bottom, -80)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .onvoAnimation(OnvoMotion.fade, value: line)
    }

    private var title: String {
        if store.isGuest { return tr("membership.action.signIn") }
        guard offer?.plan.tier == .creator else { return tr("membership.action.subscribePlus") }
        return tr(store.canUpgrade ? "membership.action.upgradeCreator" : "membership.action.chooseCreator")
    }

    private var canBuy: Bool {
        offer != nil && isOnline && store.shop.allowsPurchases && (store.activity == .idle || isBuying)
    }

    private var line: String {
        if isBuying { return tr("membership.action.purchasing") }
        if !isOnline { return tr("membership.error.offline") }
        if !store.shop.allowsPurchases { return tr("membership.error.notAllowed") }
        guard let offer else { return "" }
        return tr(offer.plan.period == .annual ? "membership.legal.yearly" : "membership.legal.monthly",
                  ["price": MembershipWords.price(offer.displayPrice)])
    }

    private func act() {
        if store.isGuest {
            // Back to the plans afterwards. Nothing is bought by itself.
            router.asMember(.plans) { [router, focus] in router.present(.membership(focus ?? MembershipFocus())) }
            return
        }
        guard let plan = offer?.plan else { return }
        Task {
            if let problem = await store.buy(plan) { toasts.error(MembershipWords.problem(problem)) }
        }
    }
}
