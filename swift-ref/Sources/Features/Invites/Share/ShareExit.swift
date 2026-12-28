import SwiftUI

/// Leads from a share sheet to another place. The sheet can be the app's own, a sheet of one
/// screen, or a part of the player, and each of them has to go in its own way first.
@MainActor
struct ShareExit: DynamicProperty {
    @Environment(AppRouter.self) private var router
    @Environment(\.playerLinks) private var player
    @Environment(\.dismiss) private var dismiss

    func callAsFunction(_ next: @escaping @MainActor (AppRouter) -> Void) {
        let router = router
        if let player {
            player.session.panel = nil
        } else if router.sheet == nil {
            dismiss()
        } else {
            return next(router)
        }
        Task {
            // UIKit refuses a new sheet while the last one is still on its way out.
            try? await Task.sleep(for: .milliseconds(450))
            next(router)
        }
    }
}
