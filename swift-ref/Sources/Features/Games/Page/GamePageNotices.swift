import SwiftUI

extension GamePageModel.Notice {
    /// Says what became of a tap.
    /// - Parameter creator: the username of the game's maker.
    @MainActor
    func show(in toasts: ToastCenter, creator: String) {
        switch self {
        case .updated: toasts.info(tr("games.page.updated"))
        case .rateFailed(let error): toasts.error(GameFailure.text(error, else: "games.rating.failed"))
        case .pinned(let isOn): toasts.success(tr(isOn ? "games.owner.pin.done" : "games.owner.unpin.done"))
        case .pinFailed(let error): toasts.error(GameFailure.text(error, else: "games.owner.pin.failed"))
        case .blocked: toasts.success(tr("postMenu.blocked", ["username": creator]))
        case .blockFailed(let outcome): toasts.error(tr(Self.reason(outcome)))
        }
    }

    @MainActor
    private static func reason(_ outcome: Relationships.Outcome) -> String {
        guard NetworkStatus.shared.isOnline else { return "games.offline.action" }
        return switch outcome {
        case .unavailable: "ui.failure.forbidden.short"
        case .gone: "ui.failure.notFound.short"
        default: "ui.failure.other.short"
        }
    }
}
