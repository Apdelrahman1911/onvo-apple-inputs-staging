import SwiftUI

extension View {
    /// Explains why the server refused an upload. Fill it in the `catch` of the upload:
    ///
    ///     if let limit = UploadLimit(error) { uploadLimit = limit } else { toasts.failure(error) }
    func uploadLimitAlert(_ limit: Binding<UploadLimit?>) -> some View {
        modifier(UploadLimitAlert(limit: limit))
    }
}

private struct UploadLimitAlert: ViewModifier {
    @Binding var limit: UploadLimit?
    @Environment(MembershipStore.self) private var store
    @State private var showsPlans = false

    func body(content: Content) -> some View {
        content
            .alert(tr(limit == .month ? "membership.storage.month" : "membership.storage.full"),
                   isPresented: Binding(get: { limit != nil }, set: { if !$0 { limit = nil } }), presenting: limit) { _ in
                // Members already have the larger limit.
                if !store.hasPlus { Button(tr("membership.action.explorePlus")) { showsPlans = true } }
                Button(tr("common.close"), role: .cancel) {}
            } message: { limit in
                Text(text(limit))
            }
            .plansSheet(isPresented: $showsPlans, focus: MembershipFocus(plan: .plus))
    }

    private func text(_ limit: UploadLimit) -> String {
        if !store.hasPlus { return tr("membership.storage.plus") }
        return tr(limit == .month ? "membership.storage.wait" : "membership.storage.free")
    }
}
