import SwiftUI

/// Switches between launch, sign-in and the app.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings

    var body: some View {
        #if DEBUG
        if let name = DemoMode.gallery {
            GalleryPage(name: name).id(settings.locale)
        } else {
            app
        }
        #else
        app
        #endif
    }

    private var app: some View {
        ZStack {
            if model.isRegionBlocked { RegionScreen().transition(.opacity) } else { stages }
        }
        .animation(.easeOut(duration: 0.3), value: model.isRegionBlocked)
        // Text direction and every string change at once with the language.
        .id(settings.locale)
        .modifier(UnheardSignOutAlert())
    }

    private var stages: some View {
        ZStack {
            switch model.phase {
            case .launching:
                LaunchView().transition(UIAccessibility.isReduceMotionEnabled ? AnyTransition.opacity : .opacity.combined(with: .scale(scale: 1.06)))
            case .signedOut:
                AuthView().transition(.opacity)
            case .guest, .signedIn:
                // One shell for both, so a guest who signs in stays where they are.
                // After a login has ended nothing of it stays, whatever was open.
                AppShell()
                    .id(model.visit.id).allowsHitTesting(!model.isLeaving).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: stage)
        .environment(\.guestAvatarUrl, model.status?.guestAvatarUrl)
    }

    private var stage: Int {
        switch model.phase {
        case .launching: 0
        case .signedOut: 1
        case .guest, .signedIn: 2
        }
    }
}

#if DEBUG
/// The page of a gallery with this name, for screenshots of the shared components.
private struct GalleryPage: View {
    let name: String

    var body: some View {
        if let page = ComponentGallery.Page(rawValue: name) {
            ComponentGallery(page: page)
        } else if let page = MediaGallery.Page(rawValue: name) {
            MediaGallery(page: page)
        } else if name == "GameShareCard" {
            InviteGallery()
        } else {
            Text(verbatim: "No gallery page is called \(name).")
        }
    }
}
#endif

/// Continues the system launch screen without a visible change, and only adds a
/// spinner when the start takes longer than it should.
struct LaunchView: View {
    @State private var isSlow = false

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            Image("LaunchMark")
                .accessibilityLabel(OnvoConfig.Brand.appName)
        }
        .overlay(alignment: .bottom) {
            ProgressView()
                .opacity(isSlow ? 0.7 : 0)
                .padding(.bottom, OnvoSpacing.xxl * 2)
        }
        // The system centers its launch screen on the whole display.
        .ignoresSafeArea()
        .task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.easeIn(duration: 0.4)) { isSlow = true }
        }
    }
}
