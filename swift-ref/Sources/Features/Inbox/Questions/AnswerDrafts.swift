import Foundation

/// Unfinished answers by question. They outlive the sheet and the app, and end with the login.
actor AnswerDrafts {
    /// Names the login. Nil keeps the texts in memory only.
    private let owner: String?
    private let folder: URL
    private var texts: [String: String]?
    /// More than anybody has open. The oldest go first.
    private static let limit = 60

    init(owner: String?, directory: URL? = nil) {
        self.owner = Self.name(owner)
        folder = Self.folder(in: directory)
    }

    private static func name(_ owner: String?) -> String? {
        owner.map { String($0.filter { $0.isLetter || $0.isNumber || $0 == "_" }) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func folder(in directory: URL?) -> URL {
        let support = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("onvo-answers", isDirectory: true)
    }

    /// Deletes the answers of everybody else. Works without an open inbox: whoever signs out may
    /// never have looked at it since the app started.
    static func clean(keeping owner: String?, directory: URL? = nil) {
        let own = name(owner).map { $0 + ".json" }
        let files = try? FileManager.default.contentsOfDirectory(at: folder(in: directory), includingPropertiesForKeys: nil)
        for file in files ?? [] where file.lastPathComponent != own { try? FileManager.default.removeItem(at: file) }
    }

    deinit {
        // This goes with its login. The texts are for nobody then, unless the server ended the
        // login and the same account may come back.
        #if canImport(Security)
        guard let owner, let file, owner != TokenStore().account, owner != LeftWork().owner else { return }
        try? FileManager.default.removeItem(at: file)
        #endif
    }

    private nonisolated var file: URL? { owner.map { folder.appendingPathComponent($0 + ".json") } }

    func text(for question: String) -> String? { all()[question] }

    /// An empty text removes the draft.
    func save(_ text: String, for question: String) {
        var texts = all()
        let isEmpty = text.allSatisfy(\.isWhitespace)
        guard texts[question] != (isEmpty ? nil : text) else { return }
        texts[question] = isEmpty ? nil : text
        if texts.count > Self.limit, let oldest = texts.keys.min(by: { (Int($0) ?? 0) < (Int($1) ?? 0) }) { texts[oldest] = nil }
        self.texts = texts
        write(texts)
    }

    private func all() -> [String: String] {
        if let texts { return texts }
        // Answers of another account on this device go.
        Self.clean(keeping: owner, directory: folder.deletingLastPathComponent())
        let read = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        texts = read
        return read
    }

    private func write(_ texts: [String: String]) {
        guard let file else { return }
        guard !texts.isEmpty, let data = try? JSONEncoder().encode(texts) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var place = folder
        try? place.setResourceValues(values)
        #else
        try? data.write(to: file, options: .atomic)
        #endif
    }
}
