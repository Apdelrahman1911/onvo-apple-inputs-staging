import SwiftUI

extension View {
    /// Pull to refresh that always finishes. Use this and never `refreshable`: the system cancels the work of a
    /// `refreshable` as soon as the page is drawn again, and the first answer that arrives does just that. Every
    /// other answer of the same pull would be lost.
    func refreshes(_ action: @escaping @MainActor () async -> Void) -> some View {
        refreshable { await Task { await action() }.value }
    }
}
