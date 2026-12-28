import SwiftUI

extension MembershipStore {
    /// `PlanCards` has something to say.
    var hasPlanNews: Bool { verifyingSince != nil || paymentIssue != nil || approval != nil || notice != nil }
}

/// Everything about a payment that cannot wait: activation, approval, a failed card.
struct PlanCards: View {
    @Environment(MembershipStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    let isRaised: Bool
    let openBilling: () -> Void
    @State private var isSlow = false

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            if let since = store.verifyingSince { verifying(since) }
            if let issue = store.paymentIssue { payment(issue) }
            if let plan = store.approval, store.verifyingSince == nil {
                PlanCard(.hourglass, tr("membership.approval.title"),
                         tr("membership.approval.body", ["plan": MembershipWords.name(plan.tier)]), isRaised: isRaised) {}
            }
            if let notice = store.notice { card(notice) }
        }
        .onvoAnimation(value: store.verifyingSince)
        .onvoAnimation(value: store.notice)
        .onvoAnimation(value: store.paymentIssue)
        .onvoAnimation(value: store.approval)
    }

    private func verifying(_ since: Date) -> some View {
        PlanCard(.hourglass, tr("membership.verifying.title"), tr(isSlow ? "membership.verifying.slow" : "membership.verifying.body"),
                 isBusy: !isSlow, isRaised: isRaised) {
            if isSlow { checkAgain }
        }
        .task(id: since) {
            isSlow = false
            let left = 20 - Date().timeIntervalSince(since)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            if !Task.isCancelled { isSlow = true }
        }
    }

    @ViewBuilder
    private func payment(_ issue: PaymentIssue) -> some View {
        switch issue {
        case .appleGrace(let until):
            PlanCard(.wallet, tr("membership.payment.title"), until.map {
                tr("membership.payment.grace", ["date": MembershipWords.date($0), "plan": MembershipWords.name(store.renewal?.plan.tier ?? .plus)])
            } ?? tr("membership.payment.retry"), tone: .warning, isRaised: isRaised) { updatePayment }
        case .appleRetry:
            PlanCard(.wallet, tr("membership.payment.title"), tr("membership.payment.retry"), tone: .warning, isRaised: isRaised) { updatePayment }
        case .webDue:
            PlanCard(.wallet, tr("membership.payment.title"), tr("membership.payment.web"), tone: .warning, isRaised: isRaised) {
                // The billing page takes money outside of the App Store. Only the store of the United States allows a way there.
                if store.country == "USA" {
                    OnvoButton(tr("membership.action.managePayment"), kind: .inverse, size: .small, action: openBilling)
                }
            }
        case .webWaiting: webWaiting
        }
    }

    private var webWaiting: some View {
        PlanCard(.hourglass, tr("membership.payment.webWaiting"), nil, isRaised: isRaised) { checkAgain }
    }

    @ViewBuilder
    private func card(_ notice: MembershipStore.Notice) -> some View {
        switch notice {
        case .otherAccount: PlanCard(.people, tr("membership.other.title"), tr("membership.other.body"), isRaised: isRaised) {}
        case .otherAccountBefore:
            PlanCard(.people, tr("membership.other.title"), tr("membership.other.past"), isRaised: isRaised) { SupportButton() }
        case .testPurchase: PlanCard(.info, tr("membership.test.title"), tr("membership.test.body"), isRaised: isRaised) {}
        case .rejected: PlanCard(.alert, tr("membership.error.rejected"), nil, tone: .warning, isRaised: isRaised) { SupportButton() }
        case .webPayment:
            // The order itself may already say so above.
            if store.paymentIssue != .webWaiting, store.paymentIssue != .webDue { webWaiting }
        case .webPlan(let until):
            PlanCard(.info, until.map { tr("membership.payment.webSwitch", ["date": MembershipWords.date($0)]) } ?? tr("membership.state.billedWeb"),
                     nil, isRaised: isRaised) {}
        case .billingDown: PlanCard(.offline, tr("membership.payment.webUnavailable"), nil, tone: .warning, isRaised: isRaised) { checkAgain }
        }
    }

    private var checkAgain: some View {
        OnvoButton(tr("membership.action.checkAgain"), icon: .refresh, kind: .secondary, size: .small,
                   isLoading: store.activity == .checking) { Task { await store.checkAgain() } }
    }

    private var updatePayment: some View {
        OnvoButton(tr("membership.action.updatePayment"), kind: .inverse, size: .small, task: { await store.openAppStore(toasts) })
    }
}

/// One message with at most one way to act on it.
private struct PlanCard<Action: View>: View {
    enum Tone { case neutral, warning }

    private let icon: OnvoIcon
    private let title: String
    private let text: String?
    private let tone: Tone
    private let isBusy: Bool
    private let isRaised: Bool
    private let action: Action

    init(_ icon: OnvoIcon, _ title: String, _ text: String?, tone: Tone = .neutral, isBusy: Bool = false, isRaised: Bool,
         @ViewBuilder action: () -> Action) {
        self.icon = icon
        self.title = title
        self.text = text
        self.tone = tone
        self.isBusy = isBusy
        self.isRaised = isRaised
        self.action = action()
    }

    var body: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            Group {
                if isBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Icon(icon, filled: true, size: 22).foregroundStyle(tone == .warning ? OnvoColor.warning : OnvoColor.textSecondary)
                }
            }
            .frame(minWidth: 26, minHeight: 26)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    if let text { Text(text).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                action
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: isRaised)
        .transition(.opacity)
    }
}

extension MembershipStore {
    /// Apple's own page of the subscription: renewal, period, payment and cancelling.
    func openAppStore(_ toasts: ToastCenter) async {
        do {
            try await shop.manage()
        } catch {
            toasts.error(tr("membership.error.manage"))
        }
        await refreshRenewal()
    }
}

/// Writes to support. Without a mail app the address is copied.
struct SupportButton: View {
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toasts
    private static let address = "support@onvo.me"

    var body: some View {
        OnvoButton(tr("auth.menu.support"), icon: .mail, kind: .secondary, size: .small) {
            guard let url = URL(string: "mailto:\(Self.address)?subject=ONVO%20membership") else { return }
            openURL(url) { isOpen in
                guard !isOpen else { return }
                UIPasteboard.general.string = Self.address
                toasts.success(tr("settings.about.emailCopied", ["email": OnvoFormat.leftToRight(Self.address)]))
            }
        }
    }
}
