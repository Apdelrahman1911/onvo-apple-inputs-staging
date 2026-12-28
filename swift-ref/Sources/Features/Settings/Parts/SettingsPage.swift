import SwiftUI

/// The frame of every page in Settings: one column, the title in the bar, and a word about the
/// connection when what is shown is only the last copy.
struct SettingsPage<Content: View>: View {
    private let title: String
    private let offline: String
    private let content: Content

    /// - Parameter offline: what the page can still do without a connection.
    init(_ title: String, offline: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.offline = offline ?? tr("settings.home.offline")
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OfflineBanner(offline)
                VStack(alignment: .leading, spacing: OnvoSpacing.section) { content }
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.top, OnvoSpacing.sm)
                    .padding(.bottom, OnvoSpacing.xxl)
            }
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shows its content once the settings are known: at once from the last visit, otherwise after
/// a placeholder with the same shape.
struct LoadedSettings<Content: View>: View {
    private let content: (SettingsInfo, AccountPreferences) -> Content
    @Environment(SettingsStore.self) private var store

    init(@ViewBuilder content: @escaping (SettingsInfo, AccountPreferences) -> Content) { self.content = content }

    var body: some View {
        // One container for all states, so that a change of state does not start another load.
        VStack(alignment: .leading, spacing: OnvoSpacing.section) {
            if let info = store.shown, let preferences = store.preferences {
                content(info, preferences)
            } else if store.info.error != nil {
                SettingsFailure(tr("settings.home.error")) { await store.load() }
            } else {
                SettingsSkeleton()
            }
        }
        .task { await store.loadIfStale() }
    }
}

/// A part of the settings that did not load. Offline it says so instead of blaming the server.
struct SettingsFailure: View {
    private let title: String
    private let retry: () async -> Void

    init(_ title: String, retry: @escaping () async -> Void) {
        self.title = title
        self.retry = retry
    }

    var body: some View {
        let isOnline = NetworkStatus.shared.isOnline
        EmptyState(art: isOnline ? .broken : .offline, title: title, message: isOnline ? nil : tr("auth.error.offline")) {
            OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary, task: retry)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, OnvoSpacing.xl)
    }
}

struct SettingsSkeleton: View {
    var groups = [4, 3]
    var label = "settings.home.loading"
    @Environment(\.isOnSheet) private var isOnSheet

    var body: some View {
        VStack(spacing: OnvoSpacing.section) {
            ForEach(groups.indices, id: \.self) { group in
                VStack(spacing: 0) {
                    ForEach(0..<groups[group], id: \.self) { row in
                        HStack(spacing: OnvoSpacing.md) {
                            SkeletonCircle(size: 24)
                            SkeletonLine(width: row.isMultiple(of: 2) ? 150 : 210)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, OnvoSpacing.lg)
                        .frame(minHeight: 52)
                    }
                }
                .padding(.vertical, 6)
                .cardSurface(isRaised: isOnSheet)
            }
        }
        .skeleton()
        .accessibilityLabel(tr(label))
    }
}

private struct OnSheetKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// For parts that stand on a page and on a sheet. Cards on a sheet need the raised surface.
    var isOnSheet: Bool {
        get { self[OnSheetKey.self] }
        set { self[OnSheetKey.self] = newValue }
    }
}
