import SwiftUI

/// Settings, or one section of them. Every section is a page of its own, so a link can open it.
struct SettingsView: View {
    let section: AppLink.SettingsSection?

    var body: some View {
        switch section {
        case nil: SettingsHome()
        case .profile: ProfileEditor()
        case .account: AccountView()
        case .sessions: DevicesView()
        case .safety: PrivacyView()
        case .inbox: InboxSettingsView()
        case .notifications: NotificationSettingsView()
        case .appearance: AppearanceView()
        case .agents: AgentsView()
        case .membership: MembershipView(focus: nil, isPushed: true)
        case .crew: CrewView()
        }
    }
}
