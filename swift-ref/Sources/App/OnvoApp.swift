import SwiftUI

@main
struct OnvoApp: App {
    @State private var model = AppModel.shared
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        PerfTelemetryProbe.startIfEnabled()
        Chrome.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.settings)
                .environment(model.toasts)
                .environment(model.router)
                .environment(model.play)
                .session(model.session)
                // System dialogs, menus and spinners. A lemon "Cancel" would look like the way on, so
                // whatever is lemon asks for it.
                .tint(OnvoColor.text)
                .preferredColorScheme(model.settings.colorScheme)
                .appTraits(direction: model.settings.layoutDirection)
                .environment(\.locale, Locale(identifier: model.settings.locale.rawValue))
                .onOpenURL { url in
                    if url.isFileURL { return model.receive(file: url) }
                    if let link = AppLink(url, site: OnvoConfig.webBaseURL) { model.receive(link) }
                }
                .onContinueUserActivity("INSendMessageIntent") { activity in
                    if let link = AppLink(suggested: activity) { model.receive(link) }
                }
                .task {
                    AppDelegate.app = model
                    await model.bootstrap()
                }
        }
        .onChange(of: scenePhase) { old, new in
            if new == .active, old != .active { Task { await model.returned() } }
            if new == .background { model.left() }
        }
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in
            if isOnline, scenePhase == .active { Task { await model.networkReturned() } }
        }
    }
}

/// The parts of the system's bars that SwiftUI can not style.
private enum Chrome {
    @MainActor static func apply() {
        let title = [NSAttributedString.Key.font: OnvoFont.fixed(.headline)]
        let large = [NSAttributedString.Key.font: OnvoFont.fixed(.largeTitle)]
        UINavigationBar.appearance().titleTextAttributes = title
        UINavigationBar.appearance().largeTitleTextAttributes = large
        for state in [UIControl.State.normal, .highlighted, .disabled] {
            UIBarButtonItem.appearance().setTitleTextAttributes([.font: OnvoFont.fixed(.body)], for: state)
        }

        // Through the appearance of the bar: set on the items, the badge stayed red in an iOS 26 simulator.
        // Everything else of it stays the system's own, also the glass.
        let bar = UITabBarAppearance()
        for item in [bar.stackedLayoutAppearance, bar.inlineLayoutAppearance, bar.compactInlineLayoutAppearance] {
            item.normal.titleTextAttributes = [.font: OnvoFont.uiFont(.medium, size: 10)]
            item.selected.titleTextAttributes = [.font: OnvoFont.uiFont(.semibold, size: 10), .foregroundColor: UIColor(OnvoColor.accent)]
            item.selected.iconColor = UIColor(OnvoColor.accent)
            for state in [item.normal, item.selected] {
                state.badgeBackgroundColor = UIColor(OnvoColor.action)
                state.badgeTextAttributes = [.foregroundColor: UIColor(OnvoColor.onAction),
                                             .font: OnvoFont.uiFont(.semibold, size: 12)]
            }
        }
        UITabBar.appearance().standardAppearance = bar
        UITabBar.appearance().tintColor = UIColor(OnvoColor.accent)
        for state in [UIControl.State.normal, .selected] {
            UISegmentedControl.appearance().setTitleTextAttributes([.font: OnvoFont.fixed(.label)], for: state)
        }
    }
}
