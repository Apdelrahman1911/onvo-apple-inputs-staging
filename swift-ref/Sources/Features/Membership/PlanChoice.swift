import SwiftUI

/// The plan and the period that are on offer right now.
struct PlanChoice: Equatable {
    var tier: Membership = .plus
    var period: MembershipPlan.Period = .monthly

    /// A tap decides for good. Before that the choice follows what is known about the member.
    private var isTouched = false

    init(_ focus: MembershipFocus?) {
        if focus?.plan == .creator || focus?.topic == .builder || focus?.topic == .remix { tier = .creator }
    }

    /// The other period when this one is not for sale, but never another plan.
    func offer(in prices: PlanPrices) -> PlanOffer? {
        prices.offer(tier, period) ?? prices.periods(of: tier).first.flatMap { prices.offer(tier, $0) }
    }

    /// Somebody who had a yearly plan most likely wants it back.
    mutating func suggest(_ past: MembershipPlan?) {
        guard !isTouched, let period = past?.period else { return }
        self.period = period
    }

    mutating func choose(_ period: MembershipPlan.Period) {
        self.period = period
        isTouched = true
    }
}

/// Period and price of one plan. The amount that is billed is the largest thing on it.
struct PlanChooser: View {
    @Environment(MembershipStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var choice: PlanChoice
    let isRaised: Bool
    let retry: () -> Void

    var body: some View {
        VStack(spacing: OnvoSpacing.xl) {
            switch store.offers {
            case .idle, .loading: loading
            case .failed: problem(tr("membership.error.prices"))
            case .loaded(let prices):
                if let offer = choice.offer(in: prices) {
                    chooser(prices, offer)
                } else if choice.tier == .creator {
                    CreatorSoonCard(isRaised: isRaised)
                } else {
                    problem(tr("membership.error.region"))
                }
            }
        }
    }

    @ViewBuilder
    private func chooser(_ prices: PlanPrices, _ offer: PlanOffer) -> some View {
        let periods = prices.periods(of: offer.plan.tier)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            ForEach(periods, id: \.self) { period in
                if let choice = prices.offer(offer.plan.tier, period) {
                    PeriodCard(offer: choice, note: period == .annual ? note(prices, offer.plan.tier) : nil, isChosen: choice.plan == offer.plan, isRaised: isRaised) {
                        self.choice.choose(period)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("membership.period.label"))
    }

    private func note(_ prices: PlanPrices, _ tier: Membership) -> String? {
        prices.discount(of: tier).map { tr("membership.period.off", ["percent": $0]) }
    }

    private var loading: some View {
        HStack(spacing: 10) {
            ForEach(0..<2, id: \.self) { _ in SkeletonBox(radius: OnvoRadius.xxl).frame(height: 126) }
        }
        .skeleton()
    }

    private func problem(_ text: String) -> some View {
        InfoNote(text, icon: .alert, tone: .warning, actionTitle: tr("common.retry"), action: retry)
    }
}

/// One period with the amount that is billed. The outline means that it is chosen.
private struct PeriodCard: View {
    let offer: PlanOffer
    /// What a year saves.
    let note: String?
    let isChosen: Bool
    let isRaised: Bool
    let choose: () -> Void

    private var isYearly: Bool { offer.plan.period == .annual }
    private var unit: String { tr(isYearly ? "membership.period.perYear" : "membership.period.perMonth") }
    private var equivalent: String? { offer.perMonth.map { tr("membership.period.equivalent", ["price": MembershipWords.price($0)]) } }

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(MembershipWords.period(isYearly ? .annual : .monthly)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Spacer(minLength: 0)
                    // Both names stand on one line, with and without a saving.
                    Color.clear.frame(width: 0, height: 22)
                    if let note {
                        Text(note)
                            .onvoLabelFont(.caption, weight: .semibold)
                            .foregroundStyle(OnvoColor.accent)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 22)
                            .background(OnvoColor.fill, in: Capsule())
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: offer.displayPrice)
                        .onvoFont(.title)
                        .monospacedDigit()
                        .foregroundStyle(OnvoColor.text)
                        .minimumScaleFactor(0.5)
                    Text(unit).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                    if let equivalent { Text(equivalent).onvoFont(.caption).foregroundStyle(OnvoColor.textTertiary) }
                }
            }
            .lineLimit(1)
            .padding(OnvoSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardSurface(radius: OnvoRadius.xxl, isRaised: isRaised)
            .overlay { RoundedRectangle.onvo(OnvoRadius.xxl).strokeBorder(OnvoColor.ring, lineWidth: 2).opacity(isChosen ? 1 : 0) }
            .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
        }
        .buttonStyle(.pressable)
        .sensoryFeedback(.selection, trigger: isChosen) { _, now in now }
        .onvoAnimation(OnvoMotion.control, value: isChosen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// Where the prices of Creator will stand once the App Store sells it.
private struct CreatorSoonCard: View {
    let isRaised: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(tr("membership.creator.soon")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
            Text(tr("membership.creator.soonNote")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, OnvoSpacing.lg)
        .cardSurface(radius: OnvoRadius.xxl, isRaised: isRaised)
        .accessibilityElement(children: .combine)
    }
}
