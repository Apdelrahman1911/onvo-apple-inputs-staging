import SwiftUI

/// Help, the rules, and which version this is.
struct AboutSection: View {
    @State private var showsLicenses = false
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
    private var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            GroupedSection(tr("settings.about.title")) {
                ActionRow(tr("settings.about.help"), icon: .support, accessory: .external) { SupportMail.write() }
                ActionRow(tr("settings.about.terms"), icon: .document, accessory: .chevron) { open("terms") }
                ActionRow(tr("settings.about.privacy"), icon: .lock, accessory: .chevron) { open("privacy") }
                ActionRow(tr("settings.about.data"), detail: tr("settings.about.dataText"), icon: .download, accessory: .external, action: askForData)
                ActionRow(tr("settings.about.licenses"), icon: .code, accessory: .chevron) { showsLicenses = true }
            }
            Button(action: copyVersion) {
                Text(tr("settings.about.version", ["version": version, "build": build]))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textTertiary)
                    .frame(minHeight: OnvoSize.touch)
                    .padding(.horizontal, OnvoSpacing.lg)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
        }
        .navigationDestination(isPresented: $showsLicenses) { LicensesView() }
    }

    private func open(_ page: String) { router.present(.page(OnvoConfig.webBaseURL.appendingPathComponent(page))) }

    private func copyVersion() {
        UIPasteboard.general.string = "ONVO \(version) (\(build)), iOS \(UIDevice.current.systemVersion)"
        toasts.success(tr("settings.about.versionCopied"))
    }

    /// The address of the privacy policy. Without a mail app it can still be used elsewhere.
    private func askForData() {
        let address = "privacy@onvo.me"
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = address
        mail.queryItems = [URLQueryItem(name: "subject", value: tr("settings.about.dataSubject"))]
        guard let url = mail.url else { return }
        UIApplication.shared.open(url) { isOpen in
            guard !isOpen else { return }
            UIPasteboard.general.string = address
            toasts.info(tr("settings.about.emailCopied", ["email": OnvoFormat.leftToRight(address)]))
        }
    }
}
