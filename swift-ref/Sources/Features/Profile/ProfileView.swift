import SwiftUI

/// Somebody's profile, or the own one reached through a link.
struct ProfileView: View {
    let target: ProfileTarget
    @Environment(AppModel.self) private var app

    var body: some View { ProfilePage(target: target, api: app.api, isRoot: false) }
}

/// The same page in a sheet, over the app or over a running game.
struct ProfileSheetPage: View {
    let target: ProfileTarget

    var body: some View { PageSheet { ProfileView(target: target) } }
}

/// Any page of the app in a sheet. It has a stack of its own, so whatever is opened there leads back to it.
struct PageSheet<Root: View>: View {
    @ViewBuilder let root: () -> Root
    @State private var stack = AppRouter.Stack()
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var stack = stack
        NavigationStack(path: $stack.path) {
            root()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Label(tr("common.close"), onvo: .close) }
                            .tint(OnvoColor.text)
                            .keyboardShortcut(.cancelAction)
                    }
                }
                .onvoDestinations()
        }
        .environment(\.isInPageSheet, true)
        .onAppear { router.enter(stack) }
        .onDisappear { router.leave(stack) }
    }
}

private struct PageSheetKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The page lies in a sheet, so what is below that sheet does not hide it.
    var isInPageSheet: Bool {
        get { self[PageSheetKey.self] }
        set { self[PageSheetKey.self] = newValue }
    }
}

/// The tab with the own profile.
struct YouView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let user = app.status?.user {
            let handle = user.username ?? user.id
            ProfilePage(target: ProfileTarget(handle: handle, author: Author(user, username: handle)), api: app.api, isRoot: true)
                // The page keeps its handle, and nobody is found by an old name.
                .id("\(user.id)/\(handle)")
        } else {
            // Signed in without a network since the start of the app.
            ProfileMissing(reason: .failed(.transport(URLError(.notConnectedToInternet)))) { Task { await app.refreshStatus() } }
                .background(OnvoColor.canvas.ignoresSafeArea())
                .task { await app.refreshStatus() }
        }
    }
}

private extension Author {
    init(_ user: Status.User, username: String) {
        self.init(id: user.id, username: username, displayName: user.displayName, avatarUrl: user.avatarUrl,
                  isVerified: user.isVerified)
    }
}

#if DEBUG
#Preview("Creator") {
    NavigationStack { ProfileView(target: ProfileTarget(handle: "sana")).onvoDestinations() }.previewsApp()
}

#Preview("Private, Arabic") {
    NavigationStack { ProfileView(target: ProfileTarget(handle: "nadia")).onvoDestinations() }
        .previewsApp()
        .environment(\.locale, Locale(identifier: "ar"))
        .environment(\.layoutDirection, .rightToLeft)
}

#Preview("You, large text") {
    NavigationStack { YouView().onvoDestinations() }
        .previewsApp()
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
