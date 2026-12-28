#if DEBUG
import SwiftUI

/// The plans in every state, without a purchase or an account.
private struct PlansPreview: View {
    @State private var store: MembershipStore
    var focus: MembershipFocus?

    init(_ json: String?, focus: MembershipFocus? = nil, welcome: Membership? = nil, prepare: (MembershipStore) -> Void = { _ in }) {
        let store = MembershipStore(api: OnvoAPI(client: APIClient()), shop: DemoShop())
        if let json, let status = try? JSONDecoder().decode(MembershipStatus.self, from: Data(json.utf8)) { store.status = .loaded(status) }
        store.welcome = welcome
        prepare(store)
        _store = State(initialValue: store)
        self.focus = focus
    }

    var body: some View {
        MembershipPage(focus: focus, isPushed: false)
            .background(OnvoColor.sheet)
            .environment(store)
            .task { await store.loadOffers() }
            .previewsApp()
    }
}

private let free = #"{"plusActive":false,"appleAvailable":true}"#
private let paid = #"{"plusActive":true,"appleAvailable":true,"plan":"plus_monthly","state":"active","provider":"apple","currentPeriodEnd":"2027-01-23T12:00:00Z"}"#

#Preview("Free") { PlansPreview(free) }
#Preview("From a voice lock") { PlansPreview(free, focus: MembershipFocus(topic: .voice)) }
#Preview("Guest") { PlansPreview(nil) }
#Preview("Plus") { PlansPreview(paid) }
#Preview("Activation waits") { PlansPreview(free) { $0.verifyingSince = Date() } }
#Preview("Another account") { PlansPreview(free) { $0.notice = .otherAccountBefore } }
#Preview("Arabic") {
    PlansPreview(free).environment(\.locale, Locale(identifier: "ar")).environment(\.layoutDirection, .rightToLeft)
}
#Preview("Large text") { PlansPreview(free).environment(\.dynamicTypeSize, .accessibility3) }
#Preview("Locks") {
    VStack(spacing: 20) {
        PlusLock(topic: .messages)
        PlusLock(topic: .voice, size: .mark)
    }
    .padding()
    .previewsApp()
}
#endif
