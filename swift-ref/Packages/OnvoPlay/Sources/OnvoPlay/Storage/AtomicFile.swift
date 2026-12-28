import Foundation

/// Replaces a file completely or not at all, also when the app or the phone stops halfway.
enum AtomicFile {
    static func write(_ data: Data, to file: URL) throws {
        let manager = FileManager.default
        let directory = file.deletingLastPathComponent()
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let draft = directory.appendingPathComponent(".\(UUID().uuidString).draft")
        do {
            try data.write(to: draft)
            // A rename can reach the disk before the bytes it points at, so those go first.
            let handle = try FileHandle(forWritingTo: draft)
            defer { try? handle.close() }
            try handle.synchronize()
            guard rename(draft.path, file.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
        } catch {
            try? manager.removeItem(at: draft)
            throw error
        }
    }
}
