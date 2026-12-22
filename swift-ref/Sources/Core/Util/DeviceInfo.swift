import Foundation
import UIKit

/// Full device descriptor sent to `POST /devices`, so the backend stores a clean,
/// complete record alongside the push token: OS version, the *real* hardware
/// model, manufacturer, and a stable per-install device id.
struct DeviceInfo: Sendable {
    let platform: String
    let osVersion: String
    let deviceModel: String
    let deviceManufacturer: String
    let deviceId: String?
    let appVersion: String

    @MainActor
    static func current() -> DeviceInfo {
        DeviceInfo(
            platform: "ios",
            osVersion: UIDevice.current.systemVersion,
            deviceModel: hardwareModelIdentifier,
            deviceManufacturer: "Apple",
            // Stable for this app/vendor across launches; resets on full uninstall.
            deviceId: UIDevice.current.identifierForVendor?.uuidString,
            appVersion: (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.0"
        )
    }

    /// Precise hardware identifier (e.g. "iPhone15,2") via `uname`, not the
    /// generic "iPhone" that `UIDevice.model` returns.
    static var hardwareModelIdentifier: String {
        var sysinfo = utsname()
        uname(&sysinfo)
        let id = withUnsafeBytes(of: &sysinfo.machine) { raw -> String in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        return id.isEmpty ? UIDevice.current.model : id
    }
}
