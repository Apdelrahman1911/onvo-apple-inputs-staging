import Foundation

/// A row of `GET devices`: one place where the account is signed in.
struct DeviceRow: Sendable, Identifiable, Equatable {
    let id: String
    let sessionId: String?
    /// The session this app uses.
    let isCurrent: Bool
    let platform: String?
    let osVersion: String?
    let deviceModel: String?
    let deviceManufacturer: String?
    let deviceId: String?
    let appVersion: String?
    let ipAddress: String?
    let lastSeenAt: String?
    let createdAt: String?

    var label: DeviceNames.Label { DeviceNames.label(platform: platform, model: deviceModel) }
}

extension DeviceRow: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, sessionId, isCurrent, platform, osVersion, deviceModel, deviceManufacturer
        case deviceId, appVersion, ipAddress, lastSeenAt, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        sessionId = c.readID(.sessionId)
        isCurrent = c.read(.isCurrent, or: false)
        platform = c.readText(.platform)
        osVersion = c.readText(.osVersion)
        deviceModel = c.readText(.deviceModel)
        deviceManufacturer = c.readText(.deviceManufacturer)
        deviceId = c.readText(.deviceId)
        appVersion = c.readText(.appVersion)
        ipAddress = c.readText(.ipAddress)
        lastSeenAt = c.read(.lastSeenAt)
        createdAt = c.read(.createdAt)
    }
}
