import SwiftUI

/// The first screen of a phone without an account. Looking around first is always possible.
struct AuthView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        SignInHost(api: app.api, reason: nil, leave: app.lookAround)
            .environment(\.authSurface, OnvoColor.canvas)
    }
}

/// Asks a guest to sign in for something that needs an account. What they wanted runs afterwards.
struct SignInSheet: View {
    let reason: SignInReason
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SignInHost(api: app.api, reason: reason) { dismiss() }
            .environment(\.authSurface, OnvoColor.sheet)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
    }
}

#if DEBUG
#Preview("First start") { AuthView().previewsApp() }

#Preview("Save a game") {
    Color.clear.sheet(isPresented: .constant(true)) { SignInSheet(reason: .save) }.previewsApp()
}

#Preview("Arabic, large text") {
    AuthView()
        .previewsApp()
        .environment(\.locale, Locale(identifier: "ar"))
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
