import Foundation

/// Keeps the plan and its picture on this phone, for one account. The plan of somebody else
/// is thrown away.
actor PlanStore {
    static let shared = PlanStore()
    /// A number for the next write. It grows across all plans of this launch, like the clock.
    static var turn: Int { Int(DispatchTime.now().uptimeNanoseconds / 1000) }

    private struct File: Codable {
        /// Nil for a plan that a guest began. It belongs to whoever signs in next.
        var owner: String?
        var plan: GamePlan
    }

    private let root: URL
    /// Writes come from tasks of their own and may arrive out of order.
    private var newest = 0

    init(directory: URL? = nil) {
        let support = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        root = support.appendingPathComponent("onvo-plan", isDirectory: true)
    }

    func load(for account: String?) -> (plan: GamePlan, picture: Data?)? {
        guard let data = try? Data(contentsOf: planFile), var file = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        if let owner = file.owner, owner != account {
            // Without an account nobody knows yet who this is. It is only not shown.
            if account != nil { try? FileManager.default.removeItem(at: root) }
            return nil
        }
        let picture = file.plan.hasPicture ? try? Data(contentsOf: pictureFile) : nil
        file.plan.hasPicture = picture != nil
        return (file.plan, picture)
    }

    /// - Parameters:
    ///   - picture: only when it is new. Nil keeps the file that is there.
    ///   - turn: a number that grows with every write. A late older one is dropped.
    func save(_ plan: GamePlan, picture: Data? = nil, for account: String?, turn: Int) {
        guard turn > newest else { return }
        newest = turn
        guard !plan.isEmpty, let data = try? JSONEncoder().encode(File(owner: account, plan: plan)) else {
            try? FileManager.default.removeItem(at: root)
            return
        }
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if !plan.hasPicture {
            try? FileManager.default.removeItem(at: pictureFile)
        } else if let picture {
            try? picture.write(to: pictureFile, options: .atomic)
        }
        try? data.write(to: planFile, options: .atomic)
        #if os(iOS)
        // "On this device" has to be true for backups too.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var place = root
        try? place.setResourceValues(values)
        #endif
    }

    /// Started over, or signed out. Writes that are still on their way are for nobody.
    func erase(turn: Int) {
        newest = max(newest, turn)
        try? FileManager.default.removeItem(at: root)
    }

    private var planFile: URL { root.appendingPathComponent("plan.json") }
    private var pictureFile: URL { root.appendingPathComponent("picture.jpg") }
}
