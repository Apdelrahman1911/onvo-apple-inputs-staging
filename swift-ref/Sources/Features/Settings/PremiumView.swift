import SwiftUI
import StoreKit

/// onvo Plus paywall + active state. Subscriptions are purchased via **native
/// Apple In-App Purchase (StoreKit 2)**; the signed transaction is handed to the
/// backend for validation, and Apple manages billing. Active state reflects the
/// backend `plus_active` after verification.
///
/// Layout follows a benefits-before-price hierarchy: a brand hero, the value
/// (feature list) high on the page, then a stacked plan selector with Annual
/// pre-selected (anchored against Monthly by a live monthly-equivalent), and one
/// prominent "Subscribe · price" call to action. Glass + the brand violet are
/// rationed — the owned-state card is the single tinted-glass surface and the CTA
/// is the single most-saturated element — so the screen reads premium, not loud.
struct PremiumView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    @State private var store = StoreKitManager()
    @State private var status: PlusStatus?
    @State private var plan: SubscriptionsAPI.Plan = .annual
    @State private var working = false
    /// Drives the one-shot entrance (hero bloom fade-in + tile/pill scale-in).
    @State private var appeared = false

    /// The ONLY source of truth for "you have Plus" — the server. A local StoreKit
    /// entitlement alone does NOT count (features are all server-gated).
    private var isActive: Bool { status?.plusActive == true }
    /// Apple says this device is subscribed but the server hasn't confirmed yet —
    /// a transient post-purchase window. Surface it honestly (a real "finishing
    /// activation" state with a retry) instead of a misleading "Manage".
    private var pendingSync: Bool { store.entitled && !isActive }

    private enum ScreenState: Equatable { case buy, active, syncing }
    private var screenState: ScreenState { isActive ? .active : (pendingSync ? .syncing : .buy) }

    private let features: [(String, String, String)] = [
        ("checkmark.seal.fill", "premium.feature.verified", "premium.feature.verifiedDesc"),
        ("eye.fill", "premium.feature.senderHint", "premium.feature.senderHintDesc"),
        ("link", "premium.feature.linkCard", "premium.feature.linkCardDesc"),
        ("arrow.uturn.backward", "premium.feature.unsend", "premium.feature.unsendDesc"),
        ("checkmark.message.fill", "premium.feature.readReceipts", "premium.feature.readReceiptsDesc"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.xl) {
                hero
                stateRegion
                featureList
            }
            .padding(OnvoSpacing.lg)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        // Identity lives in the hero ("onvo Plus" wordmark + mark), so the nav bar
        // stays titleless — no duplicated "onvo Plus" in the header.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: plan)
        .sensoryFeedback(.impact(weight: .light), trigger: working)
        // One-shot entrance; each animated property scopes its own .animation(value:)
        // so it can't be re-triggered by unrelated recomputes (plan/status/working).
        .onAppear { appeared = true }
        .task {
            // Screenshot/demo: skip StoreKit entirely (it can't reach the App Store
            // when launched via simctl) so no "billing unavailable" alert/toast
            // covers the paywall — the plan cards fall back to placeholder prices.
            if DemoMode.isActive { status = try? await model.api.subscriptions.me(); return }
            status = try? await model.api.subscriptions.me()
            guard !isActive else { return }
            await store.loadProducts()
            if store.loadFailed || status?.appleAvailable != true { toasts.error(tr("premium.errorUnavailable")) }
            // If Apple says subscribed but the server hasn't confirmed, heal on open.
            if pendingSync {
                await model.reconcileAppleEntitlement()
                status = try? await model.api.subscriptions.me()
            }
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: OnvoSpacing.sm) {
            // A crown emblem on its own gradient tile — the premium "king" mark.
            ZStack {
                RoundedRectangle(cornerRadius: OnvoRadius.xxl, style: .continuous)
                    .fill(OnvoColor.brandGradient)
                Image(systemName: "crown.fill")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 88, height: 88)
            // Glass-edge catch along the top-leading rim.
            .overlay(
                RoundedRectangle(cornerRadius: OnvoRadius.xxl, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.55), .clear],
                                       startPoint: .topLeading, endPoint: .center),
                        lineWidth: 1)
            )
            .shadow(color: OnvoColor.brand.opacity(0.5), radius: 22, y: 10)
            .scaleEffect(appeared ? 1 : 0.92)
            .animation(.easeOut(duration: 0.45), value: appeared)

            // Uppercase the "onvo" wordmark → "ONVO Plus".
            Text(tr("premium.title").replacingOccurrences(of: "onvo", with: "ONVO", options: [.caseInsensitive]))
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
            Text(tr("premium.tagline"))
                .font(.headline.weight(.semibold))
                .foregroundStyle(OnvoColor.brand)
            Text(tr("premium.subtitle"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, OnvoSpacing.lg)
        // Soft brand bloom that bleeds up under the (possibly absent) nav bar — the
        // only off-neutral background element. Set as a background so it never
        // affects layout, and one-shot only to protect ScrollView performance.
        .background(alignment: .top) {
            Circle()
                .fill(OnvoColor.brandGlow)
                .frame(width: 240, height: 240)
                .blur(radius: 60)
                .offset(y: -20)
                .opacity(appeared ? 1 : 0)
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.45), value: appeared)
        }
    }

    // MARK: - State region (buy / active / syncing)

    private var stateRegion: some View {
        Group {
            switch screenState {
            case .active:  activeCard.transition(stateTransition)
            case .syncing: syncingCard.transition(stateTransition)
            case .buy:     buyRegion.transition(stateTransition)
            }
        }
        .animation(.snappy, value: screenState)
    }

    private var stateTransition: AnyTransition {
        .opacity.combined(with: .move(edge: .bottom))
    }

    // MARK: - Buy state

    private var buyRegion: some View {
        VStack(spacing: OnvoSpacing.lg) {
            // iOS 26 morphs the plan capsules + CTA cohesively; harmless passthrough
            // on iOS 17–25.
            GlassContainer {
                VStack(spacing: OnvoSpacing.md) {
                    plans
                    subscribeCTA
                }
            }
            trustLine
            // Restore purchases is required by App Review (Guideline 3.1.1) for
            // auto-renewable subscriptions — keep it.
            Button(tr("premium.restore")) { restore() }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .disabled(working)
        }
    }

    private var plans: some View {
        VStack(spacing: OnvoSpacing.md) {
            planCard(.annual, title: tr("premium.planAnnual"), unit: tr("premium.perYear"),
                     note: tr("premium.annualNote"))
                .overlay(alignment: .topTrailing) { bestValuePill }
            planCard(.monthly, title: tr("premium.planMonthly"), unit: tr("premium.perMonth"),
                     note: nil)
        }
        // Leave headroom so the floating "Best value" pill isn't clipped.
        .padding(.top, OnvoSpacing.sm)
    }

    private var bestValuePill: some View {
        Text(tr("premium.bestValue"))
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(OnvoColor.brandGradient, in: Capsule())
            .scaleEffect(appeared ? 1 : 0.8)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: appeared)
            .offset(x: -OnvoSpacing.md, y: -10)
    }

    private func planCard(_ p: SubscriptionsAPI.Plan, title: String, unit: String, note: String?) -> some View {
        let selected = plan == p
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { plan = p }
        } label: {
            HStack(spacing: OnvoSpacing.md) {
                radio(selected)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    if let note {
                        Text(note).font(.footnote.weight(.semibold)).foregroundStyle(OnvoColor.brand)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(displayPrice(p)).font(.title3.weight(.bold))
                        Text(unit).font(.caption).foregroundStyle(.secondary)
                    }
                    // Anchor: Annual's real per-month cost, derived from the App
                    // Store price (never a hardcoded symbol). Omitted when the
                    // product is unavailable (demo / load failure).
                    if p == .annual, let perMonth = annualMonthlyEquivalent {
                        Text(perMonth).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(OnvoSpacing.lg)
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous)
                    .strokeBorder(selected ? OnvoColor.brand : Color.clear, lineWidth: 2)
            )
            // The one modest lift in the buy state — focuses the eye on the choice.
            .shadow(color: selected ? OnvoColor.brand.opacity(0.22) : .clear, radius: 14, y: 6)
        }
        .buttonStyle(.plain)
    }

    private func radio(_ selected: Bool) -> some View {
        ZStack {
            Circle()
                .strokeBorder(selected ? OnvoColor.brand : Color(.tertiaryLabel), lineWidth: 2)
                .frame(width: 22, height: 22)
            Circle()
                .fill(OnvoColor.brand)
                .frame(width: 12, height: 12)
                .scaleEffect(selected ? 1 : 0)
                .opacity(selected ? 1 : 0)
        }
    }

    private var subscribeCTA: some View {
        Button { subscribe() } label: {
            HStack(spacing: OnvoSpacing.sm) {
                if working { ProgressView().tint(.white) }
                Text(ctaLabel).font(.headline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, OnvoSpacing.xs)
            .foregroundStyle(.white)
        }
        .buttonStyle(.glassProminent)
        .disabled(working || status?.appleAvailable != true || store.product(for: plan) == nil)
    }

    private var trustLine: some View {
        HStack(spacing: OnvoSpacing.xs) {
            Image(systemName: "lock.fill").font(.caption2)
            Text(tr("premium.secure")).font(.caption2)
        }
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }

    // MARK: - Active / syncing states

    private var activeCard: some View {
        VStack(spacing: OnvoSpacing.md) {
            ZStack {
                Circle().fill(OnvoColor.brandGradient).frame(width: 56, height: 56)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(tr("premium.activeTitle")).font(.title3.weight(.bold)).foregroundStyle(.primary)
            if let end = status?.currentPeriodEnd {
                Text(tr(status?.state == "canceled" ? "premium.activeCancelled" : "premium.activeRenew", ["date": RelativeTime.short(end)]))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button(tr("premium.manage"), action: manage).buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity)
        .padding(OnvoSpacing.xl)
        // The single tinted-glass surface in the app's paywall — the "reward".
        .glass(.tinted(OnvoColor.brand),
               in: RoundedRectangle(cornerRadius: OnvoRadius.xxl, style: .continuous))
    }

    /// Apple-subscribed but the server hasn't confirmed: tell the truth (no false
    /// "Manage") and offer a one-tap retry that re-hands the transaction to the
    /// backend and surfaces the reason if it still can't activate.
    private var syncingCard: some View {
        VStack(spacing: OnvoSpacing.md) {
            // Static glyph — a perpetual (repeatForever) spinner here interfered
            // with the sheet's interactive swipe-to-dismiss.
            ZStack {
                Circle().fill(Color(.tertiarySystemFill)).frame(width: 56, height: 56)
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Text(tr("premium.syncTitle")).font(.headline).foregroundStyle(.primary)
            Text(tr("premium.syncBody"))
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(working ? tr("premium.subscribing") : tr("premium.syncRetry")) { syncNow() }
                .buttonStyle(.glassProminent)
                .foregroundStyle(.white)
                .disabled(working)
        }
        .frame(maxWidth: .infinity)
        .padding(OnvoSpacing.xl)
        .glass(.regular, in: RoundedRectangle(cornerRadius: OnvoRadius.xxl, style: .continuous))
    }

    private func syncNow() {
        working = true
        Task {
            await model.reconcileAppleEntitlement()
            status = try? await model.api.subscriptions.me()
            working = false
            if !isActive { toasts.error(tr("premium.errorSync")) }
        }
    }

    // MARK: - Feature list

    private var featureList: some View {
        VStack(spacing: 0) {
            ForEach(Array(features.enumerated()), id: \.element.1) { index, feature in
                featureRow(feature)
                if index < features.count - 1 {
                    Divider().padding(.leading, OnvoSpacing.lg + 30 + OnvoSpacing.md)
                }
            }
        }
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: OnvoRadius.xxl, style: .continuous))
    }

    private func featureRow(_ feature: (String, String, String)) -> some View {
        HStack(alignment: .center, spacing: OnvoSpacing.md) {
            RoundedRectangle(cornerRadius: OnvoRadius.md, style: .continuous)
                .fill(OnvoColor.brand.opacity(0.12))
                .frame(width: 30, height: 30)
                .overlay(
                    Image(systemName: feature.0)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OnvoColor.brand)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(feature.1)).font(.subheadline.weight(.semibold))
                Text(tr(feature.2)).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, OnvoSpacing.md)
        .padding(.horizontal, OnvoSpacing.lg)
    }

    // MARK: - Price helpers

    /// The App Store-localized price for a plan, with a placeholder fallback for
    /// demo / load-failure.
    private func displayPrice(_ p: SubscriptionsAPI.Plan) -> String {
        store.product(for: p)?.displayPrice ?? (p == .monthly ? "$5.99" : "$59.99")
    }

    /// Annual price ÷ 12, formatted in the storefront's currency (never a hardcoded
    /// "$"), e.g. "$5.00/mo". `nil` when the annual product isn't loaded.
    private var annualMonthlyEquivalent: String? {
        guard let product = store.product(for: .annual) else { return nil }
        let perMonth = (product.price / 12).formatted(product.priceFormatStyle)
        return perMonth + tr("premium.perMonth")
    }

    /// The CTA carries the price ("Subscribe · $59.99/yr"), updating live as the
    /// plan toggles; plain "Subscribe" when the product is unavailable.
    private var ctaLabel: String {
        if working { return tr("premium.subscribing") }
        guard store.product(for: plan) != nil else { return tr("premium.subscribe") }
        return tr("premium.subscribe") + " · " + displayPrice(plan) + (plan == .monthly ? tr("premium.perMonth") : tr("premium.perYear"))
    }

    // MARK: - Actions

    /// Route management to whichever provider owns the subscription: Apple's
    /// system sheet for App Store buyers, the Stripe billing portal for web buyers
    /// who opened the app. Defaults to Apple on iOS when the provider is unknown.
    private func manage() {
        if status?.provider == "stripe" {
            Task {
                if let url = try? await model.api.subscriptions.portal() { openURL(url) }
                else { toasts.error(tr("premium.errorGeneric")) }
            }
        } else {
            Task { await store.showManageSubscriptions() }
        }
    }

    private func subscribe() {
        guard let product = store.product(for: plan) else { toasts.error(tr("premium.errorUnavailable")); return }
        guard let token = StoreKitManager.accountToken(forUserID: model.status?.user.id) else {
            toasts.error(tr("premium.errorUnavailable"))
            return
        }
        working = true
        Task {
            // Access could have changed since this sheet was first opened.
            guard let latest = try? await model.api.subscriptions.me() else {
                working = false
                toasts.error(tr("premium.errorUnavailable"))
                return
            }
            status = latest
            if latest.plusActive {
                working = false
                await model.refreshStatus()
                return
            }
            guard latest.appleAvailable, token == StoreKitManager.accountToken(forUserID: model.status?.user.id) else {
                working = false
                toasts.error(tr("premium.errorUnavailable"))
                return
            }
            switch await store.purchase(product, appAccountToken: token) {
            case .success:
                await activate()
            case .cancelled, .pending:
                working = false
            case .failed:
                toasts.error(tr("premium.errorGeneric"))
                working = false
            }
        }
    }

    /// Restore an existing subscription (reinstall / new login) and re-link it to
    /// the current account server-side.
    private func restore() {
        working = true
        Task {
            let ok = await store.restore()
            await activate()
            if !ok, !isActive { toasts.error(tr("premium.errorRestore")) }
            working = false
        }
    }

    /// Refresh the server-confirmed status after a purchase or restore.
    private func activate() async {
        status = try? await model.api.subscriptions.me()
        await model.refreshStatus()
        // If the purchase's link POST lost a race (or failed transiently), re-hand
        // the verified StoreKit entitlement to the backend before giving up.
        if model.status?.user.plusActive != true {
            await model.reconcileAppleEntitlement()
            status = try? await model.api.subscriptions.me()
        }
        working = false
        if isActive { dismiss() }
    }
}

/// onvo Plus presented as a self-contained upsell sheet — expanded (`.large`) so
/// the full plan picker + feature list is visible at a glance. Reused by every
/// locked feature's "unlock" CTA (who-asked, unsend, premium card styles).
struct PremiumSheet: View {
    var body: some View {
        NavigationStack { PremiumView() }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
    }
}
