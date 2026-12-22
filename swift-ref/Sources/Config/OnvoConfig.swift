import Foundation

/// App-wide configuration. The iOS client authenticates against the same custom
/// JWT auth as the web app (access token + refresh + anonymous `vuse`), so all
/// calls go through the onvo API rather than a third-party SDK.
enum OnvoConfig {
    /// THE single source of truth for the API base URL (includes the `/v3`
    /// prefix) — the whole `APIClient` resolves through this. Change it here, or
    /// override per-build with the `ONVO_API_BASE_URL` Info.plist key (build
    /// setting), and every request follows.
    static let apiBaseURL: URL = {
        if let raw = (Bundle.main.object(forInfoDictionaryKey: "ONVO_API_BASE_URL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty,
           raw.hasPrefix("http"),                 // ignore an unexpanded "$(…)" placeholder
           let url = URL(string: raw) {
            return url
        }
        return URL(string: "https://api.onvo.me/v3")!
    }()

    /// Public web origin (for share links, deep-link parity, OAuth callbacks).
    static let webBaseURL = URL(string: "https://onvo.me")!

    /// Facebook App ID used as Instagram Stories' `source_application` (attribution
    /// + reliable acceptance). Set via the `ONVO_FB_APP_ID` build setting → Info.plist.
    /// Reuse the same ID configured for the React Native Instagram-stories share.
    static let facebookAppID: String? = {
        guard let raw = (Bundle.main.object(forInfoDictionaryKey: "ONVO_FB_APP_ID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }   // ignore unexpanded placeholder
        return raw
    }()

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
        static let appName = "onvo"
        static let plusName = "onvo Plus"
        static let guestName = "ONVO Guest"
    }
}
