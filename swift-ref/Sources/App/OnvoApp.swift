import SwiftUI

@main
struct OnvoApp: App {
    @State private var model = AppModel()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.settings)
                // ToastCenter presents native system alerts (no overlay needed);
                // injected so views can resolve it via @Environment.
                .environment(model.toasts)
                // Neutral global tint keeps default chrome (context menus, toolbar
                // icons, nav back buttons) clean white/black. Brand purple is applied
                // deliberately where it's an accent (toggles, primary CTA, links).
                .tint(.primary)
                // Screenshot/demo captures are dark-theme (matches the web landing);
                // otherwise follow the user's appearance preference.
                .preferredColorScheme(DemoMode.isActive ? .dark : model.settings.colorScheme)
                .environment(\.layoutDirection, model.settings.layoutDirection)
                .environment(\.locale, Locale(identifier: model.settings.locale.localeIdentifier))
                .task { await model.bootstrap() }
        }
    }
}
