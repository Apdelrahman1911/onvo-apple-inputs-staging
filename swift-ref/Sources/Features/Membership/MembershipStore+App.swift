import SwiftUI

extension MembershipStore {
    /// The start for whoever is here, with everything that has to follow a changed plan.
    func start(for app: AppModel) async {
        // On a start without a network somebody is signed in, and the app does not know who yet.
        guard app.isMember else {
            openAccount = { [weak app] in await app?.openAccount(of: $0) ?? .later }
            return await startAsGuest()
        }
        guard let user = app.status?.user else { return }
        await start(account: user.id, hasPlus: user.plusActive) { [weak app] in
            await app?.refreshStatus()
            await app?.session.settings.load()
            // The badge next to the own name is another one now.
            app?.session.people.ownProfileChanged()
        }
        await app.session.gifts.start(lengths: status.value?.appleGifts ?? [])
    }
}

/// The words of the plans that several views share.
@MainActor
enum MembershipWords {
    /// The brand names stay in Latin letters, in this order.
    static func brand(_ tier: Membership) -> String { tr(tier == .creator ? "membership.builder.brand" : "premium.title") }
    static func name(_ tier: Membership) -> String { tr(tier == .creator ? "membership.plan.creator" : "membership.plan.plus") }

    static func date(_ date: Date) -> String { OnvoFormat.date(date) }

    /// A price keeps its own direction and digits, whatever the sentence around it.
    static func price(_ text: String) -> String { "\u{2068}" + text + "\u{2069}" }

    static func line(_ line: PlanLine) -> String {
        switch line {
        case .renews(let day): tr("premium.activeRenew", ["date": date(day)])
        case .until(let day): tr("membership.state.until", ["date": date(day)])
        case .changes(let plan, let day): tr("membership.state.changes", ["plan": label(plan), "date": date(day)])
        }
    }

    /// "Plus, Yearly", because a change can be about the period alone.
    private static func label(_ plan: MembershipPlan) -> String {
        [name(plan.tier), plan.period.map(period)].compactMap { $0 }.joined(separator: " · ")
    }

    static func period(_ period: MembershipPlan.Period) -> String {
        tr(period == .annual ? "membership.period.yearly" : "membership.period.monthly")
    }

    static func problem(_ problem: ShopProblem) -> String {
        switch problem {
        case .offline: tr("membership.error.offline")
        case .region: tr("membership.error.region")
        case .notAllowed: tr("membership.error.notAllowed")
        case .unavailable: tr("premium.errorUnavailable")
        case .cancelled, .failed: tr("membership.error.purchase")
        }
    }
}

extension Membership {
    var seal: BadgeArtwork { self == .creator ? .creator : .plus }
}
