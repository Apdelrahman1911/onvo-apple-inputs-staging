import SwiftUI

/// Gives ONVO Plus to somebody: for how long, what it costs, and that it has arrived.
struct GiftSheet: View {
    let person: Author
    /// They host the room this was opened from, and Plus lets them turn on its voice.
    var isForRoom = false

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var months = 1
    @State private var answer: GiftStore.Answer?
    @State private var isGiving = false
    @State private var problem: String?

    private var gifts: GiftStore { app.session.gifts }
    private var chosen: GiftPrice? { gifts.prices.first { $0.months == months } ?? gifts.prices.first }

    var body: some View {
        NavigationStack {
            GeometryReader { screen in
                ScrollView {
                    VStack(spacing: 0) {
                        PlanHero(art: .plus, title: title, text: text, topInset: screen.safeAreaInsets.top,
                                 isSealed: answer == .sent, person: person)
                        if answer == nil { choices.transition(.opacity) }
                    }
                    .padding(.bottom, OnvoSpacing.xl)
                    .readableWidth(560)
                    .frame(maxWidth: .infinity)
                }
                .ignoresSafeArea(.container, edges: .top)
                .scrollBounceBehavior(.basedOnSize)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
            .background(OnvoColor.sheet.ignoresSafeArea())
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(onvo: .close) }.accessibilityLabel(tr("common.close")).tint(OnvoColor.text)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isGiving)
        .onvoAnimation(value: answer)
        .sensoryFeedback(.success, trigger: answer) { _, now in now == .sent }
        .task {
            // Opened from a link or right after the start, the prices may still be on their way.
            if gifts.prices.isEmpty { await app.session.membership.start(for: app) }
            if await gifts.canGive(to: person.id) == false, !isGiving, answer == nil { answer = .impossible }
        }
    }

    // MARK: Words

    private var title: String {
        switch answer {
        case .sent: tr("gift.sent")
        case .waiting: tr("gift.waiting")
        default: tr("gift.title")
        }
    }

    private var text: String {
        let name = ["name": person.name]
        return switch answer {
        case .sent: tr("gift.sent.body", name)
        case .waiting: tr("gift.waiting.body", name)
        case .impossible: tr("gift.impossible", name)
        default: tr(isForRoom ? "gift.lead.room" : "gift.lead", name)
        }
    }

    // MARK: Choosing

    private var choices: some View {
        VStack(spacing: OnvoSpacing.md) {
            if gifts.prices.isEmpty {
                grid { ForEach(0..<4, id: \.self) { _ in SkeletonBox(radius: OnvoRadius.xxl).frame(height: 88) } }.skeleton()
            } else {
                grid {
                    ForEach(gifts.prices) { price in
                        GiftLengthCard(price: price, saving: price.saving(over: gifts.prices.first), isChosen: price == chosen) { months = price.months }
                    }
                }
                .disabled(isGiving)
            }
            if let problem { InfoNote(problem, icon: .alert, tone: .warning).transition(.opacity) }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .onvoAnimation(OnvoMotion.control, value: problem)
    }

    private func grid(@ViewBuilder _ content: () -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10, content: content)
    }

    private var bar: some View {
        VStack(spacing: 10) {
            if answer == nil {
                OnvoButton(chosen.map { tr("gift.buy", ["price": MembershipWords.price($0.displayPrice)]) } ?? tr("gift.title"),
                           icon: .gift, size: .large, fullWidth: true,
                           isLoading: isGiving, action: give)
                    .disabled(chosen == nil || !gifts.allowsPurchases)
                Text(tr("gift.terms", ["name": person.name]))
                    .onvoFont(.caption)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilitySortPriority(1)
            } else {
                OnvoButton(tr("common.done"), size: .large, fullWidth: true) { dismiss() }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.md)
        .frame(maxWidth: .infinity)
        .background(OnvoColor.sheet)
    }

    private func give() {
        guard let chosen, !isGiving else { return }
        isGiving = true
        problem = nil
        Task {
            switch await gifts.give(chosen.months, to: person.id) {
            case .cancelled: break
            case .failed(let reason):
                problem = MembershipWords.problem(reason)
                Haptics.play(.failure)
            case let done: answer = done
            }
            isGiving = false
        }
    }
}

/// One length with its price. The outline means that it is chosen, like on the plans.
private struct GiftLengthCard: View {
    let price: GiftPrice
    let saving: Int?
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(GiftWords.length(price.months)).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Spacer(minLength: 0)
                    Color.clear.frame(width: 0, height: 22)
                    if let saving {
                        Text(tr("membership.period.off", ["percent": saving]))
                            .onvoLabelFont(.caption, weight: .semibold)
                            .foregroundStyle(OnvoColor.accent)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 22)
                            .background(OnvoColor.fill, in: Capsule())
                    }
                }
                Text(verbatim: price.displayPrice).onvoFont(.title2).monospacedDigit().foregroundStyle(OnvoColor.text)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(OnvoSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: OnvoRadius.xxl, isRaised: true)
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

@MainActor
enum GiftWords {
    static func length(_ months: Int) -> String { GiftLength.text(months, locale: L.shared.locale.format()) }
}

/// On somebody's profile, for those who can be given Plus. It stays away where gifts are not sold.
struct GiftButton: View {
    let person: Author
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.isOnGlow) private var isOnGlow

    private var isOffered: Bool {
        app.isMember && !person.hasPlan && !person.isBusiness && person.id != app.status?.user.id && !app.session.gifts.prices.isEmpty
    }

    var body: some View {
        if isOffered {
            Button { router.present(.gift(person)) } label: {
                Icon(.gift, size: 21)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.text)
                    .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                    .background(isOnGlow ? OnvoColor.glowFill : OnvoColor.plainFill, in: Circle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(tr("gift.title"))
        }
    }
}
