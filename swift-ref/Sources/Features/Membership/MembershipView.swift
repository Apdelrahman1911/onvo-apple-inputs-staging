import SwiftUI

/// The plans: what a member has, or what Plus adds and costs.
///
///     MembershipView(focus: MembershipFocus(topic: .voice))      in a sheet
///     MembershipView(focus: nil, isPushed: true)                 on a navigation stack
struct MembershipView: View {
    let focus: MembershipFocus?
    var isPushed = false

    @Environment(MembershipStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        presented
            .interactiveDismissDisabled(store.activity == .buying)
            .sensoryFeedback(.success, trigger: store.welcome) { _, now in now != nil }
            .task { await open() }
            .task { await store.watchShop() }
            .onChange(of: store.sellablePlans) { Task { await store.loadOffers() } }
            .onDisappear {
                // The place that opened the plans may close them as soon as its lock is gone.
                guard let tier = store.welcome else { return }
                store.welcome = nil
                toasts.success(MembershipWelcomeView.title(tier))
            }
    }

    @ViewBuilder
    private var presented: some View {
        if isPushed {
            content.background(OnvoColor.canvas.ignoresSafeArea())
        } else {
            NavigationStack {
                content
                    .background(OnvoColor.sheet.ignoresSafeArea())
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { dismiss() } label: { Image(onvo: .close) }
                                .accessibilityLabel(tr("common.close"))
                                .tint(OnvoColor.text)
                        }
                    }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var content: some View {
        ZStack {
            if let tier = store.welcome {
                MembershipWelcomeView(tier: tier, returns: focus?.topic != nil, isRaised: !isPushed) { next in greeted(next) }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            } else {
                MembershipPage(focus: focus, isPushed: isPushed).transition(.opacity)
            }
        }
        .onvoAnimation(value: store.welcome)
    }

    private func open() async {
        await store.start(for: app)
        // The App Store can take long. What the person has chosen before does not wait for it.
        async let settings: Void = store.isCreator ? app.session.settings.load() : ()
        await store.loadOffers()
        await settings
    }

    private func greeted(_ next: MembershipWelcomeView.Next) {
        store.welcome = nil
        switch next {
        case .plan: break
        case .back: dismiss()
        case .login:
            router.closeLocalSheets()
            router.open(.settings(.account), in: .you)
        case .rooms:
            router.closeLocalSheets()
            router.open(.rooms(nil), in: .games)
        }
    }
}
