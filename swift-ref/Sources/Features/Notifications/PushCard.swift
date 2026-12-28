import SwiftUI
import UserNotifications

/// Asks for push notifications in the place where their use is plain to see. Never at launch.
struct PushCard: View {
    /// Whether the system would still ask, or only its settings can help.
    enum Access { case unknown, askable, denied, settled }

    let access: Access
    let decided: () -> Void
    @AppStorage(PushCard.key) private var hiddenUntil = 0.0
    @Environment(\.openURL) private var openURL

    static let key = "onvo.alerts.push.hiddenUntil"
    private static let pause = 30.0 * 24 * 3600

    static func isShown(_ access: Access, hiddenUntil: Double, now: Date = Date()) -> Bool {
        (access == .askable || access == .denied) && now.timeIntervalSince1970 >= hiddenUntil
    }

    static func currentAccess() async -> Access {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .askable
        case .denied: .denied
        default: .settled
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            HStack(alignment: .top, spacing: OnvoSpacing.md) {
                Icon(.bell, filled: true, size: 22)
                    .foregroundStyle(OnvoColor.onAction)
                    .padding(11)
                    .background(OnvoColor.action, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("alerts.push.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(tr("alerts.push.text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            FlowLayout(spacing: OnvoSpacing.sm) {
                if access == .denied {
                    OnvoButton(tr("alerts.push.settings"), size: .small) {
                        if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(settings) }
                    }
                } else {
                    OnvoButton(tr("alerts.push.action"), size: .small, task: ask)
                }
                OnvoButton(tr("alerts.push.later"), kind: .secondary, size: .small, action: hide)
            }
        }
        .padding(.vertical, OnvoSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ask() async {
        let isGranted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        // Somebody who just said no does not need the same card with another button.
        if isGranted { UIApplication.shared.registerForRemoteNotifications() } else { hide() }
        decided()
        await PushPermission.askForTracking()
    }

    private func hide() {
        withOnvoAnimation { hiddenUntil = Date().timeIntervalSince1970 + Self.pause }
    }
}
