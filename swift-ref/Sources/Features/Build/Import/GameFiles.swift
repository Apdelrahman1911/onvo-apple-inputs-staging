import Foundation
import UniformTypeIdentifiers

/// Takes in what somebody picked, dropped or opened with ONVO. The files may still be in iCloud,
/// so this can take a while and happens away from the main thread.
enum GameFiles {
    /// `mjs` has no type of its own in the system.
    static let fileTypes: [UTType] = [.zip, .html, .javaScript] + ["mjs", "htm"].compactMap { UTType(filenameExtension: $0) }
    static let dropTypes: [UTType] = fileTypes + [.folder]

    static func read(_ url: URL, limits: GameLimits.Build) async throws -> ImportedGame {
        let reader = FileReader(limits: limits)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let isScoped = url.startAccessingSecurityScopedResource()
                    defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                    continuation.resume(with: Result { try reader.game(at: url) })
                }
            }
        } onCancel: {
            reader.cancel()
        }
    }

    /// Files that another app hands over are copies. Nobody else clears them away.
    static func discard(_ url: URL) {
        let ours = [FileManager.default.temporaryDirectory.path, NSHomeDirectory() + "/Documents/Inbox"]
        guard ours.contains(where: { url.resolvingSymlinksInPath().path.hasPrefix(URL(fileURLWithPath: $0).resolvingSymlinksInPath().path + "/") })
        else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// What was dropped disappears after the callback, so it is copied first.
    static func copy(of provider: NSItemProvider) async -> URL? {
        guard let type = dropTypes.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) }) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                guard let url else { return continuation.resume(returning: nil) }
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                let copy = folder.appendingPathComponent(url.lastPathComponent)
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: url, to: copy)
                    continuation.resume(returning: copy)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

/// Copies the files into the app, one at a time and never through memory. What was picked can
/// only be read for a moment, and the upload may take much longer.
private final class FileReader: @unchecked Sendable {
    private let limits: GameLimits.Build
    private let coordinator = NSFileCoordinator()
    private let lock = NSLock()
    private var wasCancelled = false

    init(limits: GameLimits.Build) { self.limits = limits }

    private var isCancelled: Bool { lock.withLock { wasCancelled } }

    func cancel() {
        lock.withLock { wasCancelled = true }
        // Ends the wait for a download.
        coordinator.cancel()
    }

    func game(at url: URL) throws -> ImportedGame {
        let name = url.lastPathComponent
        let folder = try ImportFolder()
        let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? url.hasDirectoryPath
        if isFolder {
            return try GameImport.website(files(in: url, to: folder), source: .folder, fileName: name, folder: folder, limits: limits)
        }
        switch url.pathExtension.lowercased() {
        case "zip":
            let archive = try copy(url, to: folder, limit: GameImport.archiveBytes(limits))
            // Unpacked it is of no use any more, and it may be as large as the game.
            defer { try? FileManager.default.removeItem(at: archive.url) }
            return try GameImport.archive(archive.url, fileName: name, into: folder, limits: limits,
                                          inflate: RawInflate.unpack) { self.isCancelled }
        case "html", "htm":
            let page = try copy(url, to: folder, limit: limits.bytes)
            return try GameImport.page(page.url, bytes: page.bytes, fileName: name, folder: folder, limits: limits)
        case "js", "mjs":
            let script = try copy(url, to: folder, limit: limits.bytes)
            return try GameImport.script(script.url, bytes: script.bytes, fileName: name, folder: folder, limits: limits)
        default:
            throw ImportProblem.unsupportedFile
        }
    }

    private func files(in root: URL, to folder: ImportFolder) throws -> [GameFile] {
        guard let paths = FileManager.default.enumerator(atPath: root.path) else { throw ImportProblem.access }
        // The first count is for what the folder claims, the second for what was really copied.
        var intake = FileIntake(limits)
        var files: [GameFile] = [], bytes = 0
        while let found = paths.nextObject() as? String {
            let path = Self.downloaded(found)
            let name = (path as NSString).lastPathComponent
            let isDirectory = paths.fileAttributes?[.type] as? FileAttributeType == .typeDirectory
            if isDirectory {
                // Such as `.git`, which can hold thousands of files.
                if name.hasPrefix(".") || name.hasPrefix("__MACOSX") { paths.skipDescendants() }
                continue
            }
            // A link could lead out of the folder.
            guard paths.fileAttributes?[.type] as? FileAttributeType == .typeRegular else { continue }
            let size = path == found ? (paths.fileAttributes?[.size] as? NSNumber)?.intValue ?? 0 : 0
            guard try intake.accepts(path, size: size) else { continue }
            let file = try copy(root.appendingPathComponent(path), to: folder, limit: limits.bytes - bytes)
            bytes += file.bytes
            files.append(GameFile(path: path, bytes: file.bytes, url: file.url))
        }
        return files
    }

    /// Before its download an iCloud file can stand in the folder as ".name.icloud".
    private static func downloaded(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        guard name.hasPrefix("."), name.hasSuffix(".icloud"), name.count > 8 else { return path }
        return ((path as NSString).deletingLastPathComponent as NSString).appendingPathComponent(String(name.dropFirst().dropLast(7)))
    }

    /// Asking through the coordinator downloads the file first.
    private func copy(_ url: URL, to folder: ImportFolder, limit: Int) throws -> (url: URL, bytes: Int) {
        if isCancelled { throw CancellationError() }
        let target = folder.place()
        var refusal: NSError?
        var result: Result<Int, any Error> = .failure(ImportProblem.access)
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &refusal) { place in
            result = Result {
                func size(_ file: URL) throws -> Int { try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 }
                guard try size(place) <= limit else { throw GameImport.tooLarge(limits) }
                try FileManager.default.copyItem(at: place, to: target)
                // It may have changed in between. The copy does not.
                let bytes = try size(target)
                guard bytes <= limit else { throw GameImport.tooLarge(limits) }
                return bytes
            }
        }
        do {
            return (target, try result.get())
        } catch {
            throw error as? ImportProblem ?? ImportProblem(writing: error)
        }
    }
}
