import SwiftUI

private struct PostChangesKey: EnvironmentKey {
    static let defaultValue: PostChanges? = nil
}

extension EnvironmentValues {
    /// Not observable, because lists listen to it instead of drawing it.
    var postChanges: PostChanges? {
        get { self[PostChangesKey.self] }
        set { self[PostChangesKey.self] = newValue }
    }
}

extension View {
    /// `@Environment(GameChoices.self)` and the others in every screen below.
    func session(_ session: MemberSession) -> some View {
        environment(session.live)
            .environment(session.games)
            .environment(session.rooms)
            .environment(session.invites)
            .environment(session.engagement)
            .environment(\.postChanges, session.posts)
            .environment(session.stories)
            .environment(session.outbox)
            .environment(session.people)
            .environment(session.settings)
            .environment(session.membership)
    }
}
