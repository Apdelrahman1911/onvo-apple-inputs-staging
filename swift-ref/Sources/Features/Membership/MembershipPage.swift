import SwiftUI

struct MembershipPage: View {
    let focus: MembershipFocus?
    let isPushed: Bool

    @Environment(MembershipStore.self) private var store
    @Environment(SettingsStore.self) private var settings
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.colorScheme) private var scheme
    @State private var choice: PlanChoice
    @State private var billing: WebPage?
    @State private var editsCard = false
    @State private var isTitleGone = false

    init(focus: MembershipFocus?, isPushed: Bool) {
        self.focus = focus
        self.isPushed = isPushed
        _choice = State(initialValue: PlanChoice(focus))
    }

    var body: some View {
        // Outside of the scroll view, because its content runs up behind the bar.
        GeometryReader { screen in
            ScrollView {
                VStack(spacing: 0) {
                    hero(topInset: screen.safeAreaInsets.top)
                        .onGeometryChange(for: Bool.self) { [top = screen.safeAreaInsets.top] in
                            $0.frame(in: .scrollView).maxY - 60 < top
                        } action: { isTitleGone = $0 }
                    VStack(spacing: OnvoSpacing.section) {
                        if store.status.value != nil, !NetworkStatus.shared.isOnline {
                            OfflineNote(text: tr("membership.state.stale")).padding(.horizontal, -OnvoSpacing.page)
                        }
                        // The head of the page says what a Plus member has. This says what is missing.
                        if isForRemix, store.tier == .plus { InfoNote(tr("membership.purpose.remix"), icon: .shuffle, tone: .highlight) }
                        if store.hasPlanNews { PlanCards(isRaised: !isPushed, openBilling: openBilling) }
                        stage
                    }
                    .padding(.horizontal, OnvoSpacing.page)
                    .readableWidth(560)
                }
                .padding(.bottom, OnvoSpacing.xl)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        // The bar takes the title over once it has left the page, together with its background.
        .navigationTitle(isTitleGone ? title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(isTitleGone ? .automatic : .hidden, for: .navigationBar)
        .toolbarColorScheme(scheme, for: .navigationBar)
        .bottomActionBar(isVisible: showsBar && !isBarInline) { bar }
        .sheet(item: $billing, onDismiss: { Task { await store.syncWeb() } }) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
        .sheet(isPresented: $editsCard) { LinkCardEditor() }
        .onChange(of: store.status.value?.plan ?? store.guestPlan?.plan, initial: true) { _, past in choice.suggest(past) }
    }

    // MARK: Top

    private var title: String {
        MembershipWords.brand(shownTier)
    }

    private var hasPlan: Bool { store.tier != nil }
    private var isForRemix: Bool { focus?.topic == .remix }
    /// What the member has, or what is looked at.
    private var shownTier: Membership { store.tier ?? tier }

    private func hero(topInset: CGFloat) -> some View {
        let line = store.isGuest ? store.guestLine : store.status.value.flatMap { $0.tier == nil ? nil : $0.line(renewal: store.renewal) }
        let billing = store.isGuest ? tr("membership.state.billedApple") : store.status.value.map(CurrentPlan.billing)
        let purpose = tr(shownTier == .plus ? "membership.purpose.plus" : isForRemix ? "membership.purpose.remix" : "membership.purpose.creator")
        return PlanHero(art: hasPlan ? seal(shownTier) : tier.seal, title: title, text: line.map(MembershipWords.line) ?? purpose,
                        note: hasPlan ? billing : nil, topInset: topInset,
                        surface: isPushed ? OnvoColor.canvas : OnvoColor.sheet)
    }

    @ViewBuilder
    private var stage: some View {
        if isUnknown {
            // A start without a network knows that somebody is signed in, but not who.
            if app.status == nil {
                ErrorState(message: tr("membership.error.load")) {
                    Task {
                        await app.refreshStatus()
                        await store.start(for: app)
                        await store.loadOffers()
                    }
                }
            } else {
                PlanSkeleton()
            }
        } else if store.isGuest {
            if let tier = store.tier { guest(tier) } else { offer }
        } else if let status = store.status.value {
            if let tier = status.tier { member(status, tier) } else { offer }
        } else if store.status.error != nil {
            ErrorState(message: tr("membership.error.load")) { Task { await store.refresh() } }
        } else {
            PlanSkeleton()
        }
    }

    /// A member whose plan has not been asked for yet. They must not be told to sign in.
    private var isUnknown: Bool { store.isGuest && app.isMember }

    // MARK: For sale

    private var shown: PlanOffer? { store.offers.value.flatMap { shownChoice.offer(in: $0) } }

    /// An upgrade is about Creator, whatever was chosen before.
    private var shownChoice: PlanChoice {
        var shown = choice
        if store.canUpgrade { shown.tier = .creator }
        return shown
    }

    private var tier: Membership { shownChoice.tier }

    @ViewBuilder
    private var offer: some View {
        VStack(spacing: OnvoSpacing.lg) {
            PlainTabs(selection: $choice.tier, choices: [Membership.plus, .creator].map { Choice($0, MembershipWords.name($0)) }, arrangement: .equal)
                .accessibilityLabel(tr("membership.plan.label"))
            // Read before the prices: what happens without an account.
            if store.isGuest, isForSale { InfoNote(tr("membership.guest.note"), icon: .person, tone: .highlight) }
            if isForSale {
                PlanChooser(choice: $choice, isRaised: !isPushed) { Task { await store.loadOffers() } }
            } else if store.verifyingSince == nil, store.sellablePlans.isEmpty {
                InfoNote(tr("premium.errorUnavailable"), icon: .info)
            }
            if showsBar, isBarInline { bar }
        }
        benefits(tier)
        if tier == .plus { PlanComparison(isRaised: !isPushed) }
        PlanFooter(showsTerms: shown != nil, showsAINote: tier == .creator)
    }

    /// Nothing is sold while a payment is on its way.
    private var isForSale: Bool {
        !store.sellablePlans.isEmpty && store.verifyingSince == nil && store.status.value?.checkout?.blocksPurchase != true
    }

    private var showsBar: Bool {
        guard isForSale, !isUnknown else { return false }
        guard store.isGuest || store.status.value != nil, store.tier == nil || store.canUpgrade else { return false }
        // Without a price there is nothing to agree to. While it loads the button waits in its place.
        return shown != nil || store.offers.isLoading
    }

    /// Large text and low windows need the height for the page.
    private var isBarInline: Bool { typeSize.isAccessibilitySize || height == .compact }

    private var bar: some View {
        PurchaseBar(offer: shown, surface: isBarInline ? nil : isPushed ? OnvoColor.canvas : OnvoColor.sheet)
            // iOS 26 turns a bar over dark art dark. This one stands on the page and keeps its colors.
            .environment(\.colorScheme, scheme)
    }

    private func benefits(_ tier: Membership) -> some View {
        PlanBenefitBoard(tier: tier, first: PlanBenefit(focus?.topic), isRaised: !isPushed)
    }

    // MARK: Guest

    /// Paid, and its account is not open yet, or belongs to somebody with a login.
    @ViewBuilder
    private func guest(_ tier: Membership) -> some View {
        CurrentPlan(provider: "apple", openBilling: openBilling).padding(.bottom, -OnvoSpacing.md)
        InfoNote(tr("membership.guest.later"), icon: .personPlus, tone: .highlight, actionTitle: tr("shell.guest.signIn")) {
            router.asMember(.plans) { [router] in router.present(.membership(MembershipFocus())) }
        }
        upgrade
        benefits(tier)
        PlanFooter(showsTerms: store.canUpgrade && shown != nil, showsAINote: tier == .creator || store.canUpgrade)
    }

    // MARK: Member

    @ViewBuilder
    private var upgrade: some View {
        if store.canUpgrade {
            VStack(spacing: OnvoSpacing.xl) {
                SectionHeader(tr("membership.plan.creator"), subtitle: tr("membership.purpose.creator"))
                PlanChooser(choice: Binding(get: { shownChoice }, set: { choice = $0 }), isRaised: !isPushed) { Task { await store.loadOffers() } }
                if showsBar, isBarInline { bar }
            }
        }
    }

    @ViewBuilder
    private func member(_ status: MembershipStatus, _ tier: Membership) -> some View {
        CurrentPlan(provider: status.provider, openBilling: openBilling)
        if app.needsLogin {
            InfoNote(tr("membership.guest.more"), icon: .key, tone: .highlight, actionTitle: tr("membership.guest.addLogin")) {
                router.closeLocalSheets()
                router.open(.settings(.account), in: .you)
            }
        }
        upgrade
        if tier == .creator { CreatorBadgePicker(isRaised: !isPushed) }
        benefits(tier)
        GroupedSection(isRaised: !isPushed) {
            ActionRow(tr("premium.linkCard.title"), detail: tr("membership.plus.link"), icon: .link, accessory: .chevron) { editsCard = true }
        }
        PlanFooter(showsTerms: store.canUpgrade && shown != nil, showsAINote: tier == .creator || store.canUpgrade)
    }

    private func seal(_ tier: Membership) -> BadgeArtwork {
        guard tier == .creator else { return .plus }
        return settings.preferences?.creatorBadge.flatMap(BadgeArtwork.init(rawValue:)) ?? .creator
    }

    private func openBilling() {
        Task { billing = await store.billingPage().map(WebPage.init) }
    }
}

struct WebPage: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Restoring, the terms and how renewal works.
private struct PlanFooter: View {
    @Environment(MembershipStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    let showsTerms: Bool
    let showsAINote: Bool
    @State private var page: WebPage?

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            if store.status.value?.provider != "stripe" || store.tier == nil {
                let isRestoring = store.activity == .restoring
                Button(action: restore) {
                    HStack(spacing: OnvoSpacing.sm) {
                        if isRestoring { ProgressView().controlSize(.small) }
                        Text(tr(isRestoring ? "membership.action.restoring" : "membership.action.restore")).onvoLabelFont(.label)
                    }
                    .foregroundStyle(OnvoColor.text)
                    .frame(minHeight: OnvoSize.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .disabled(store.activity != .idle)
            }
            FlowLayout(spacing: OnvoSpacing.lg, lineSpacing: 0, alignment: .center) {
                link("settings.about.terms", "terms")
                link("settings.about.privacy", "privacy")
            }
            VStack(spacing: OnvoSpacing.sm) {
                if showsTerms { Text(tr("membership.legal.details")) }
                if showsAINote { Text(tr("membership.note.ai")) }
            }
            .onvoFont(.caption)
            .foregroundStyle(OnvoColor.textTertiary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .sheet(item: $page) { SafariView(url: $0.url).ignoresSafeArea() }
    }

    private func link(_ title: String, _ path: String) -> some View {
        Button { page = WebPage(url: OnvoConfig.webBaseURL.appendingPathComponent(path)) } label: {
            Text(tr(title))
                .onvoLabelFont(.meta)
                .underline()
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(minHeight: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(.isLink)
    }

    private func restore() {
        Task {
            switch await store.restore() {
            case .restored: toasts.success(tr("membership.restored"))
            case .nothing: toasts.info(tr("membership.error.restoreNone"))
            case .failed: toasts.error(tr("membership.error.restore"))
            case .cancelled, .explained: break
            }
        }
    }
}

private struct PlanSkeleton: View {
    var body: some View {
        VStack(spacing: OnvoSpacing.section) {
            HStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { _ in SkeletonBox(radius: OnvoRadius.xxl).frame(height: 126) }
            }
            SkeletonBox(radius: OnvoRadius.card).frame(height: 220)
        }
        .skeleton()
    }
}
