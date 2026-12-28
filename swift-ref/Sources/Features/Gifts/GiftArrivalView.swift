import SwiftUI

/// ONVO Plus came as a present: from whom, for how long, and what it is good for.
struct GiftArrivalView: View {
    let order: String

    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gift: LoadState<ReceivedGift> = .idle
    @State private var hasLanded = false

    private var gifts: GiftStore { app.session.gifts }

    var body: some View {
        NavigationStack {
            GeometryReader { screen in
                ScrollView {
                    VStack(spacing: 0) {
                        PlanHero(art: .plus, title: title, text: text, note: note, topInset: screen.safeAreaInsets.top,
                                 isSealed: hasLanded || reduceMotion)
                        page
                            .padding(.horizontal, OnvoSpacing.page)
                            .readableWidth(560)
                    }
                    .padding(.bottom, OnvoSpacing.xl)
                    .frame(maxWidth: .infinity)
                }
                .ignoresSafeArea(.container, edges: .top)
                .scrollBounceBehavior(.basedOnSize)
            }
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
        .onvoAnimation(OnvoMotion.fade, value: gift.value)
        .task { await open() }
    }

    private func open() async {
        gift.begin()
        do {
            gift.finish(.success(try await gifts.gift(order)))
        } catch {
            return gift.finish(.failure(error))
        }
        gifts.didLook(at: order)
        // The plan of this member is another one now, also on the page below.
        await app.session.membership.refresh()
        await app.refreshStatus()
        withOnvoAnimation(OnvoMotion.pop) { hasLanded = true }
        Haptics.play(.success)
    }

    // MARK: Words

    private var isOver: Bool { gift.value?.isOver(at: .now) == true }

    private var title: String {
        guard let sender = gift.value?.sender else { return MembershipWords.brand(.plus) }
        return tr("gift.from", ["name": sender.name])
    }

    private var text: String {
        guard let gift = gift.value else { return "" }
        if isOver { return tr("gift.ended", ["date": gift.endsAt.map(MembershipWords.date) ?? ""]) }
        return [MembershipWords.brand(.plus), GiftWords.length(gift.months)].joined(separator: " · ")
    }

    private var note: String? {
        guard let end = gift.value?.endsAt, !isOver else { return nil }
        return tr("gift.ends", ["date": MembershipWords.date(end)])
    }

    // MARK: Page

    @ViewBuilder
    private var page: some View {
        switch gift {
        case .idle, .loading: ProgressView().padding(OnvoSpacing.xl)
        case .failed(let error):
            if error.httpStatus == 404 {
                EmptyState(icon: .gift, title: tr("gift.missing"))
            } else {
                InlineErrorState(error: error) { Task { await open() } }
            }
        case .loaded(let gift):
            VStack(spacing: OnvoSpacing.section) {
                if !isOver { benefits }
                actions(gift)
            }
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            row(.waveform, "membership.welcome.voice")
            row(.checkDouble, "membership.welcome.receipts")
            row(.link, "membership.welcome.link")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg + 4)
        .cardSurface(isRaised: true)
    }

    private func row(_ icon: OnvoIcon, _ key: String) -> some View {
        HStack(spacing: 14) {
            Icon(icon, size: 22).foregroundStyle(OnvoColor.accent).frame(minWidth: 26)
            Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// A present deserves a thank you. The room comes second, because it stays for months.
    private func actions(_ gift: ReceivedGift) -> some View {
        VStack(spacing: OnvoSpacing.sm) {
            if let sender = gift.sender {
                OnvoButton(tr("gift.thank", ["name": sender.name]), icon: .chat, size: .large, fullWidth: true) {
                    dismiss()
                    router.open(.direct(ChatPeer(handle: sender.username, author: sender)))
                }
            }
            if !isOver {
                OnvoButton(tr("rooms.create"), icon: .door, kind: .secondary, size: .large, fullWidth: true) {
                    router.present(.createRoom(nil))
                }
            }
        }
    }
}

extension View {
    /// Mount once, above the tabs. Shows a gift that came as soon as nothing else is in front.
    func giftArrivals() -> some View { modifier(GiftArrivals()) }
}

private struct GiftArrivals: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(PlayCenter.self) private var play
    @Environment(LiveUpdates.self) private var live

    /// One at a time, and never over a game, a story or another sheet.
    private var next: String? {
        guard router.sheet == nil, router.story == nil, play.stage != .fullScreen else { return nil }
        return app.session.gifts.arrived.first?.order
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: next, initial: true) { _, order in
                guard let order else { return }
                Task {
                    // Whatever was in front needs a moment to leave.
                    try? await Task.sleep(for: .milliseconds(600))
                    if next == order { router.present(.giftArrival(order)) }
                }
            }
            .task(id: app.status?.user.id) {
                guard app.isMember else { return }
                for await _ in live.changes(of: .notifications) { await app.session.gifts.check() }
            }
    }
}
