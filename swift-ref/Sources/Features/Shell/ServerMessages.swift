import SwiftUI

/// What the server wants to show as soon as the app has its first answer: a web page for an event or an ad, as a modal or
/// over the whole screen, and a system dialog such as "update available". The optional question about personal details
/// comes after them. The server decides who sees what and how often.
///
/// One thing at a time, and never over a running game, a story or another sheet: it waits until the way is free.
struct ServerMessages: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(PlayCenter.self) private var play
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var modal: ServerPage?
    @State private var cover: ServerPage?
    @State private var dialog: Status.AppDialog?
    @State private var asksDetails = false
    @State private var guestPage: Status.WebModal?
    /// Each once, until the app was in the background. The question about details comes once per start.
    @State private var shown = Set<Step>()

    private enum Step: Hashable { case page, dialog, details }

    private struct Visit: Hashable { let isGuest: Bool, isActive: Bool }

    func body(content: Content) -> some View {
        content
            .task(id: Visit(isGuest: model.phase == .guest, isActive: scenePhase == .active)) { await askForGuest() }
            .task(id: next) { await showNext() }
            .onChange(of: scenePhase) { _, phase in if phase == .background { shown.subtract([.page, .dialog]) } }
            .background {
                // Each on a view of its own: one view can present only one sheet at a time.
                Color.clear.sheet(item: $modal) { WebAdModal(page: $0) }
                Color.clear.fullScreenCover(item: $cover) { WebAdModal(page: $0) }
                Color.clear.sheet(isPresented: $asksDetails) {
                    if let user = model.status?.user { ProfileSetupView(accountID: user.id, isPrompt: true) }
                }
            }
            .alert(dialog?.title ?? "",
                   isPresented: Binding(get: { dialog != nil }, set: { if !$0 { dialog = nil } }),
                   presenting: dialog) { dialog in
                Button(dialog.buttonLabel ?? tr("common.done")) {
                    if let url = dialog.buttonUrl.flatMap(URL.init(string:)) { openURL(url) }
                }
                if dialog.dismissible ?? true { Button(tr("confirm.cancel"), role: .cancel) {} }
            } message: { dialog in
                if let body = dialog.body, !body.isEmpty { Text(verbatim: body) }
            }
    }

    private var page: Status.WebModal? { model.isMember ? model.status?.webModal : guestPage }

    private var isFree: Bool {
        modal == nil && cover == nil && dialog == nil && !asksDetails
            && router.sheet == nil && router.story == nil && play.stage != .fullScreen
    }

    private var next: Step? {
        guard scenePhase == .active, isFree else { return nil }
        if !shown.contains(.page), page?.address != nil { return .page }
        if !shown.contains(.dialog), model.status?.dialog != nil { return .dialog }
        if !shown.contains(.details), model.isMember, model.status?.user.profileSetupRequired == true,
           // Whoever paid without an account is not asked about themselves. The details wait in the settings.
           !model.needsLogin { return .details }
        return nil
    }

    private func showNext() async {
        guard let next else { return }
        switch next {
        case .page:
            guard let page else { return }
            let ready = await ServerPage.load(page, language: settings.locale.rawValue, isDark: scheme == .dark)
            // Something else opened in the meantime. The page comes when that is closed.
            guard !Task.isCancelled else { return }
            guard let ready else { return done(.page) }
            guard await wayIsFree() else { return }
            if page.fillsScreen { cover = ready } else { modal = ready }
            done(.page)
            if model.isMember { try? await model.api.auth.markWebviewSeen(page.id) } else { GuestPages.saw(page) }
        case .dialog:
            guard let message = model.status?.dialog, await wayIsFree() else { return }
            dialog = message
            done(.dialog)
            try? await model.api.auth.markDialogSeen(message.id)
        case .details:
            // Home first, then a question.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, await wayIsFree() else { return }
            asksDetails = true
            done(.details)
        }
    }

    private func done(_ step: Step) { shown.insert(step) }

    /// A sheet of a single screen tells nobody that it is open.
    private func wayIsFree() async -> Bool {
        while LocalSheets.isOpen, !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) }
        return !Task.isCancelled
    }

    private func askForGuest() async {
        guard model.phase == .guest else { return guestPage = nil }
        guard scenePhase == .active, let found = try? await model.api.auth.guestPage(done: GuestPages.done) else { return }
        guestPage = found.webModal
    }
}

/// How often this device has shown the pages for guests. Without an account nobody else can count.
enum GuestPages {
    private static let key = "onvo_guest_pages"
    private static var counts: [String: Int] { UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:] }

    /// A negative number means: often enough. The newest ones, as many as the server takes.
    static var done: [String] { counts.filter { $0.value < 0 }.keys.sorted { (Int($0) ?? 0) > (Int($1) ?? 0) }.prefix(50).map { $0 } }

    static func saw(_ page: Status.WebModal) {
        var all = counts
        let times = abs(all[page.id] ?? 0) + 1
        all[page.id] = times >= page.maxImpressions ?? 1 ? -times : times
        UserDefaults.standard.set(all, forKey: key)
    }
}
