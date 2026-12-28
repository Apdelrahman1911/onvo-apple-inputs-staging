import SwiftUI

extension View {
    /// Does something now and again for as long as this view is on screen and the app is in
    /// front, without a game over it. Coming back asks at once.
    func whileVisible(every seconds: Double, id: AnyHashable = 0, _ work: @escaping @MainActor () async -> Void) -> some View {
        modifier(WhileVisible(seconds: seconds, id: id, work: work))
    }
}

private struct WhileVisible: ViewModifier {
    let seconds: Double
    let id: AnyHashable
    let work: @MainActor () async -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(PlayCenter.self) private var play: PlayCenter?

    /// A game in front hides everything below it.
    private var isActive: Bool { phase == .active && play?.stage != .fullScreen }

    private struct Key: Hashable {
        let id: AnyHashable
        let isActive: Bool
    }

    func body(content: Content) -> some View {
        content.task(id: Key(id: id, isActive: isActive)) {
            guard isActive else { return }
            while !Task.isCancelled {
                await work()
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }
}
