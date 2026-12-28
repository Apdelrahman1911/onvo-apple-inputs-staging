import SwiftUI

/// Says that closing the account does not end a running subscription. Nothing to say, nothing
/// shown. It stands above the confirmation and never blocks it.
struct ClosingPlanNote: View {
    @Environment(MembershipStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @State private var billing: WebPage?

    var body: some View {
        switch store.closingWarning {
        case .apple:
            InfoNote(tr("membership.close.apple"), icon: .warning, tone: .warning, actionTitle: tr("membership.action.manage")) {
                Task { await store.openAppStore(toasts) }
            }
        case .web:
            InfoNote(tr("membership.close.web"), icon: .warning, tone: .warning, actionTitle: tr("membership.action.manage")) {
                Task {
                    billing = await store.billingPage().map(WebPage.init)
                    if billing == nil { toasts.error(tr("membership.error.manage")) }
                }
            }
            .sheet(item: $billing, onDismiss: { Task { await store.syncWeb() } }) { SafariView(url: $0.url).ignoresSafeArea() }
        case nil:
            EmptyView()
        }
    }
}
