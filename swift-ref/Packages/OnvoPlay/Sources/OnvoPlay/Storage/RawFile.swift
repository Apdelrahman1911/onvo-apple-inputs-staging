import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// A file that can be read at any place and from any thread. It stays readable while this
/// lives, even when somebody deletes it.
final class ReadableFile: Sendable {
    let size: Int
    private let descriptor: Int32

    init(_ file: URL) throws {
        descriptor = open(file.path, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { throw PlayError("storage_unavailable") }
        var details = stat()
        size = fstat(descriptor, &details) == 0 ? Int(details.st_size) : 0
    }

    deinit { close(descriptor) }

    /// Exactly `count` bytes, or an error.
    func read(at start: Int, count: Int) throws -> [UInt8] {
        guard start >= 0, count >= 0, start <= size - count else { throw PlayError("storage_unavailable") }
        return try [UInt8](unsafeUninitializedCapacity: count) { buffer, filled in
            while filled < count {
                let received = pread(descriptor, buffer.baseAddress! + filled, count - filled, off_t(start + filled))
                if received < 0, errno == EINTR { continue }
                guard received > 0 else { throw PlayError("storage_unavailable") }
                filled += received
            }
        }
    }

    /// The whole file, piece by piece.
    func forEachChunk(of count: Int, _ body: ([UInt8]) throws -> Void) throws {
        for start in stride(from: 0, to: size, by: count) { try body(read(at: start, count: min(count, size - start))) }
    }
}

/// A new file that is written from start to end. It knows a full disk from other trouble.
final class WritableFile {
    private(set) var count = 0
    private let descriptor: Int32

    init(_ file: URL) throws {
        descriptor = open(file.path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw Self.failure() }
    }

    deinit { close(descriptor) }

    func write(_ bytes: some ContiguousBytes) throws {
        try bytes.withUnsafeBytes { bytes in
            var written = 0
            while written < bytes.count {
                let accepted = systemWrite(descriptor, bytes.baseAddress! + written, bytes.count - written)
                if accepted < 0, errno == EINTR { continue }
                guard accepted > 0 else { throw Self.failure() }
                written += accepted
            }
            count += written
        }
    }

    /// Returns when the bytes are on the disk, so that a rename can not overtake them.
    func finish() throws {
        guard fsync(descriptor) == 0 else { throw Self.failure() }
    }

    static func failure() -> PlayError {
        PlayError([ENOSPC, EDQUOT].contains(errno) ? "storage_full" : "storage_unavailable")
    }
}

/// `write` alone would be the method of the class.
private func systemWrite(_ descriptor: Int32, _ bytes: UnsafeRawPointer, _ count: Int) -> Int {
    write(descriptor, bytes, count)
}
