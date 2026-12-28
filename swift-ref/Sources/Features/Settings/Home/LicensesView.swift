import SwiftUI

/// The open source work inside the app: the packages in project.yml and what they bring along.
/// Compare it with Package.resolved when a package changes.
struct LicensesView: View {
    private struct Project: Identifiable {
        let name: String
        let license: String
        let page: String
        var id: String { name }
    }

    private static let projects = [
        Project(name: "Firebase Apple SDK", license: "Apache 2.0", page: "https://github.com/firebase/firebase-ios-sdk/blob/main/LICENSE"),
        Project(name: "Google Utilities", license: "Apache 2.0", page: "https://github.com/google/GoogleUtilities/blob/main/LICENSE"),
        Project(name: "Google Data Transport", license: "Apache 2.0", page: "https://github.com/google/GoogleDataTransport/blob/main/LICENSE"),
        Project(name: "Promises", license: "Apache 2.0", page: "https://github.com/google/promises/blob/master/LICENSE"),
        Project(name: "nanopb", license: "zlib", page: "https://github.com/nanopb/nanopb/blob/master/LICENSE.txt"),
        Project(name: "LiveKit Swift SDK", license: "Apache 2.0", page: "https://github.com/livekit/client-sdk-swift/blob/main/LICENSE"),
        Project(name: "WebRTC", license: "BSD 3-Clause", page: "https://webrtc.googlesource.com/src/+/refs/heads/main/LICENSE"),
        Project(name: "Lobe Icons", license: "MIT", page: "https://github.com/lobehub/lobe-icons/blob/master/LICENSE"),
    ]

    @Environment(AppRouter.self) private var router

    var body: some View {
        SettingsPage(tr("settings.about.licenses")) {
            GroupedSection(footer: tr("settings.about.licensesText")) {
                ForEach(Self.projects) { project in
                    ActionRow(project.name, value: project.license, accessory: .chevron) {
                        if let url = URL(string: project.page) { router.present(.page(url)) }
                    }
                }
            }
        }
    }
}

#if DEBUG
#Preview("Licenses") { NavigationStack { LicensesView() }.previewsApp() }
#endif
