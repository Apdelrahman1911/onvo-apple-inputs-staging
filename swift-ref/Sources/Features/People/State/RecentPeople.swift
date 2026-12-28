import Foundation
import Observation

/// The last people that were opened from the search, on this device and for one account.
@MainActor @Observable
final class RecentPeople {
    static let limit = 10

    private(set) var people: [Author] = []
    @ObservationIgnored private let file: URL?

    /// Guests have no list.
    init(account: String?, directory: URL? = RecentPeople.directory) {
        file = account.flatMap { id in directory?.appendingPathComponent("recent-people-\(id).json") }
        if let file, let data = try? Data(contentsOf: file) {
            people = (try? JSONDecoder().decode([Author].self, from: data)) ?? []
        }
    }

    func opened(_ person: Author) {
        guard file != nil, !person.isGuest else { return }
        people = Array(([person] + people.filter { $0.id != person.id }).prefix(Self.limit))
        save()
    }

    func forget(_ person: Author) {
        people.removeAll { $0.id == person.id }
        save()
    }

    func clear() {
        people = []
        save()
    }

    private func save() {
        guard let file else { return }
        guard !people.isEmpty, let data = try? JSONEncoder().encode(people) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    /// The folder of the offline answers. Signing out deletes it, and these names must go then too.
    private nonisolated static var directory: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("onvo-response-cache", isDirectory: true)
    }
}
