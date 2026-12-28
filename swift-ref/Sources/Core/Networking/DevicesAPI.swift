import Foundation

/// The places where this account is signed in.
struct DevicesAPI: Sendable {
    let client: APIClient

    func list() async throws -> [DeviceRow] { try await client.array(.get("devices")).items }

    /// Signs that place out.
    func revoke(id: String) async throws { try await client.send(.delete("devices/\(id)")) }

    /// Only the fields that are sent change, so a call without a push token keeps the saved one.
    func register(info: DeviceInfo, pushToken: String? = nil) async throws {
        struct Body: Encodable {
            let platform: String?; let os_version: String?; let device_model: String?
            let device_manufacturer: String?; let device_id: String?; let app_version: String?; let push_token: String?
        }
        try await client.send(.post("devices", body: Body(
            platform: info.platform, os_version: info.osVersion, device_model: info.deviceModel,
            device_manufacturer: info.deviceManufacturer, device_id: info.deviceId,
            app_version: info.appVersion, push_token: pushToken)))
    }
}
