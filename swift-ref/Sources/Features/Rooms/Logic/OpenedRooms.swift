import Foundation
import Observation

/// A room this app opened. The service has no list of them, and one that was forgotten
/// blocks the next one until it closes by itself.
struct OpenedRoom: Codable, Hashable, Identifiable {
    let id: String
    let game: String
    let name: String
    let openedAt: Date
}

struct OpenedRoomList: Codable, Equatable {
    static let most = 12
    /// Rooms on Free end after two hours, others go on for as long as somebody plays.
    static let oldest: TimeInterval = 7 * 24 * 3600

    let account: String
    private(set) var rooms: [OpenedRoom] = []

    init(account: String) { self.account = account }

    mutating func add(_ room: OpenedRoom) {
        rooms = Array(([room] + rooms.filter { $0.id != room.id }).prefix(Self.most))
    }

    mutating func remove(_ id: String) { rooms.removeAll { $0.id == id } }
    mutating func forgetOld(at now: Date) { rooms.removeAll { now.timeIntervalSince($0.openedAt) > Self.oldest } }
}

/// Keeps the rooms of one account in a file that is encrypted while the phone is locked.
@MainActor @Observable
final class OpenedRooms {
    private(set) var rooms: [OpenedRoom] = []

    @ObservationIgnored private var list: OpenedRoomList?
    @ObservationIgnored private let file: URL?

    /// - Parameter file: nil keeps everything in memory.
    init(file: URL? = OpenedRooms.standardFile) { self.file = file }

    /// Reads what this account opened. A list of somebody else is deleted.
    func restore(for account: String) {
        guard list?.account != account else { return }
        var saved = file.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(OpenedRoomList.self, from: $0) } ?? OpenedRoomList(account: account)
        if saved.account != account {
            saved = OpenedRoomList(account: account)
            clear()
        }
        saved.forgetOld(at: .now)
        list = saved
        rooms = saved.rooms
    }

    /// Somebody's list is in memory.
    var isRestored: Bool { list != nil }

    func remember(_ room: OpenedRoom) { change { $0.add(room) } }
    func forget(_ id: String) { change { $0.remove(id) } }

    func clear() {
        list = nil
        rooms = []
        if let file { try? FileManager.default.removeItem(at: file) }
    }

    private func change(_ edit: (inout OpenedRoomList) -> Void) {
        guard var next = list else { return }
        edit(&next)
        list = next
        rooms = next.rooms
        guard let file, let data = try? JSONEncoder().encode(next) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtection])
    }

    nonisolated static var standardFile: URL? {
        if DemoMode.isActive { return nil }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("rooms-opened.json")
    }
}
