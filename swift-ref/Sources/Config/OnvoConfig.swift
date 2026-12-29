import Foundation

/// App-wide configuration. The iOS client authenticates against the same custom
/// JWT auth as the web app (access token + refresh + anonymous `vuse`), so all
/// calls go through the onvo API rather than a third-party SDK.
enum OnvoConfig {
    /// THE single source of truth for the API base URL (includes the `/v3`
    /// prefix) — the whole `APIClient` resolves through this. Change it here, or
    /// override per-build with the `ONVO_API_BASE_URL` Info.plist key (build
    /// setting), and every request follows.
    static let apiBaseURL = address("ONVO_API_BASE_URL") ?? URL(string: "https://api.onvo.me/v3")!

    /// Deployment opt-in. Builds without this setting keep the existing member-only play counter.
    static let activityV2 = (Bundle.main.object(forInfoDictionaryKey: "ONVO_ANALYTICS_V2") as? String) == "1"
        && !DemoMode.isActive

    /// Public web origin (for share links, deep-link parity, OAuth callbacks, published games).
    /// `ONVO_WEB_BASE_URL` replaces it, so that a test build never reaches the live site.
    static let webBaseURL = address("ONVO_WEB_BASE_URL") ?? URL(string: "https://onvo.me")!

    private static func address(_ key: String) -> URL? {
        guard let raw = (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              raw.hasPrefix("http") else { return nil }   // ignore an unexpanded "$(…)" placeholder
        return URL(string: raw)
    }

    /// Facebook App ID used as Instagram Stories' `source_application` (attribution
    /// + reliable acceptance). Set via the `ONVO_FB_APP_ID` build setting → Info.plist.
    /// Reuse the same ID configured for the React Native Instagram-stories share.
    static let facebookAppID: String? = {
        guard let raw = (Bundle.main.object(forInfoDictionaryKey: "ONVO_FB_APP_ID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }   // ignore unexpanded placeholder
        return raw
    }()

    /// What Instagram is told about where a story comes from. Without an ID of Facebook it is the name of the app.
    static let instagramSource = facebookAppID ?? Bundle.main.bundleIdentifier ?? "me.onvo.ONVO"

    /// Snap Kit client id for Snapchat Creative Kit ("Share to Snapchat"). Set via
    /// the `SCSDKClientId` Info.plist key. Reuse the RN Snap app's client id.
    static let snapClientID: String? = {
        guard let raw = (Bundle.main.object(forInfoDictionaryKey: "SCSDKClientId") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }
        return raw
    }()

    /// Brand identity.
    enum Brand {
        static let appName = "ONVO"
        static let guestName = "ONVO Guest"
    }
}
