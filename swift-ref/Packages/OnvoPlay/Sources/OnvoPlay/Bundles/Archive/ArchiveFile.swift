import Foundation

/// Turns an archive into the bytes of a game and back, from file to file. A game may be
/// 512 MiB, so there is never more than a small piece of it in memory.
enum ArchiveFile {
    /// Whole blocks of the cipher.
    private static let chunkBytes = 1 << 20

    /// Writes the files of the game to `output`, one after the other.
    ///
    /// `output` holds unchecked bytes until this returns: the code at the end of the archive
    /// covers all of them. Nobody may use the file before, or after an error.
    /// - Parameters:
    ///   - plainBytes: size of all files together.
    ///   - digest: also takes in the decrypted bytes.
    static func unpack(_ archive: ReadableFile, key: String, plainBytes: Int, to output: WritableFile,
                       digest: inout SHA256Hasher, progress: (Double) -> Void = { _ in }) throws {
        let start = try ArchiveFormat.locateData(in: archive, plainBytes: plainBytes)
        let salt = try archive.read(at: start, count: ArchiveFormat.saltBytes)
        var cipher = try ArchiveCipher(key: key, salt: salt)
        let verifier = try archive.read(at: start + salt.count, count: ArchiveFormat.verifierBytes)
        guard verifier == cipher.verifier else { throw PlayError("wrong_release") }

        let content = start + salt.count + verifier.count
        for offset in stride(from: 0, to: plainBytes, by: chunkBytes) {
            try Task.checkCancellation()
            var chunk = try archive.read(at: content + offset, count: min(chunkBytes, plainBytes - offset))
            try cipher.decrypt(&chunk)
            digest.update(chunk)
            try output.write(chunk)
            progress(Double(offset + chunk.count) / Double(plainBytes))
        }
        let code = try archive.read(at: content + plainBytes, count: ArchiveFormat.codeBytes)
        guard code == cipher.finish() else { throw PlayError("wrong_release") }
    }

    /// Writes the files of a game into a new archive, in the given order. They are opened one
    /// by one, because an app may not have many files open at once.
    /// - Parameter files: each with the size it was declared with.
    static func pack(_ files: [(url: URL, bytes: Int)], key: String, salt: [UInt8], to output: WritableFile,
                     digest: inout SHA256Hasher, progress: (Double) -> Void = { _ in }) throws {
        func add(_ bytes: [UInt8]) throws {
            digest.update(bytes)
            try output.write(bytes)
        }
        let plainBytes = files.reduce(0) { $0 + $1.bytes }
        var cipher = try ArchiveCipher(key: key, salt: salt)
        try add(ArchiveFormat.opening(plainBytes: plainBytes) + salt + cipher.verifier)

        // Files end anywhere, the cipher wants whole blocks.
        var chunk: [UInt8] = [], done = 0
        for (url, bytes) in files {
            let file = try ReadableFile(url)
            guard file.size == bytes else { throw PlayError.validationFailed }
            var start = 0
            while start < file.size {
                try Task.checkCancellation()
                let count = min(chunkBytes - chunk.count, file.size - start)
                chunk += try file.read(at: start, count: count)
                start += count
                guard chunk.count == chunkBytes else { continue }
                try cipher.encrypt(&chunk)
                try add(chunk)
                done += chunk.count
                progress(Double(done) / Double(plainBytes))
                chunk = []
            }
        }
        try cipher.encrypt(&chunk)
        try add(chunk + cipher.finish() + ArchiveFormat.closing(plainBytes: plainBytes))
        progress(1)
    }
}
