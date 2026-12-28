import SwiftUI

/// Says who the own message link works for, and leads to the settings that limit it.
struct MessageLinkNote: View {
    @Environment(SettingsStore.self) private var settings
    private var leave = ShareExit()

    var body: some View {
        Group {
            switch MessageLinkRule(settings.preferences) {
            case .unknown: InfoNote(tr("inbox.link.noteUnknown"))
            case .open: InfoNote(tr("inbox.link.noteOpen"), icon: .incognito, tone: .highlight)
            case .limited(let section):
                InfoNote(tr("inbox.link.noteLimited"), icon: .warning, tone: .warning, actionTitle: tr("inbox.link.review")) {
                    review(section)
                }
            }
        }
        .task { await settings.loadIfStale() }
    }

    private func review(_ section: AppLink.SettingsSection) {
        leave { router in router.open(Route.settings(section)) }
    }
}
