import Foundation

/// Reads a ZIP: stored and deflated files, no password, no ZIP64. Sizes in an archive are claims
/// by whoever made it, so the caller limits them and unpacking stops at the claimed size.
struct ZipReader {
    struct Entry: Sendable {
        let path: String
        let size: Int
        let compressedSize: Int
        fileprivate let method: Int
        fileprivate let crc: UInt32
        fileprivate let header: Int
        /// What the limit has to count.
        var countedSize: Int { max(size, method == 0 ? compressedSize : 0) }
    }

    /// Raw deflate, piece by piece. Throws when the data is damaged. In the app this is `RawInflate`.
    typealias Inflate = (_ packed: Data, _ take: (Data) throws -> Void) throws -> Void

    let entries: [Entry]
    private let bytes: Data

    /// - Parameter data: may be mapped, because it is never copied as a whole.
    init(_ data: Data) throws {
        bytes = data.startIndex == 0 ? data : Data(data)
        guard let end = Self.findEnd(bytes) else { throw ImportProblem.badArchive }
        let count = bytes.u16(end + 10), start = bytes.u32(end + 16)
        guard bytes.u16(end + 4) == 0, count != 0xFFFF, start != 0xFFFF_FFFF else { throw ImportProblem.badArchive }
        var entries: [Entry] = []
        var at = start
        for _ in 0..<count {
            guard at + 46 <= bytes.count, bytes.u32(at) == 0x0201_4B50 else { throw ImportProblem.badArchive }
            let flags = bytes.u16(at + 8), nameLength = bytes.u16(at + 28)
            let nameEnd = at + 46 + nameLength
            // The lowest bit stands for a password.
            guard flags & 1 == 0, nameEnd <= bytes.count else { throw ImportProblem.badArchive }
            let name = bytes[at + 46 ..< nameEnd]
            entries.append(Entry(path: Self.path(name),
                                 size: bytes.u32(at + 24), compressedSize: bytes.u32(at + 20),
                                 method: bytes.u16(at + 10), crc: UInt32(bytes.u32(at + 16)), header: bytes.u32(at + 42)))
            at = nameEnd + bytes.u16(at + 30) + bytes.u16(at + 32)
        }
        self.entries = entries
    }

    /// Writes one file of the archive. After an error the new file is of no use.
    func unpack(_ entry: Entry, to file: URL, inflate: Inflate, isCancelled: @escaping () -> Bool = { false }) throws {
        guard entry.header + 30 <= bytes.count, bytes.u32(entry.header) == 0x0403_4B50 else { throw ImportProblem.badArchive }
        let start = entry.header + 30 + bytes.u16(entry.header + 26) + bytes.u16(entry.header + 28)
        let end = start + entry.compressedSize
        guard end <= bytes.count else { throw ImportProblem.badArchive }

        let output: FileHandle
        do {
            try Data().write(to: file)
            output = try FileHandle(forWritingTo: file)
        } catch {
            throw ImportProblem(writing: error)
        }
        defer { try? output.close() }
        var crc = CRC32(), size = 0
        func take(_ piece: Data) throws {
            if isCancelled() { throw CancellationError() }
            size += piece.count
            guard size <= entry.size else { throw ImportProblem.badArchive }
            crc.add(piece)
            do { try output.write(contentsOf: piece) } catch { throw ImportProblem(writing: error) }
        }
        switch entry.method {
        case 0:
            for at in stride(from: start, to: end, by: 1 << 20) { try take(bytes[at ..< min(at + 1 << 20, end)]) }
        case 8:
            do {
                try inflate(bytes[start ..< end], take)
            } catch {
                throw error is ImportProblem || error is CancellationError ? error : ImportProblem.badArchive
            }
        default:
            throw ImportProblem.badArchive
        }
        guard size == entry.size, crc.value == entry.crc else { throw ImportProblem.badArchive }
    }

    /// The end record sits behind an optional comment of up to 65,535 bytes.
    private static func findEnd(_ bytes: Data) -> Int? {
        guard bytes.count >= 22 else { return nil }
        var at = bytes.count - 22
        while at >= max(0, bytes.count - 22 - 65_535) {
            if bytes.u32(at) == 0x0605_4B50 { return at }
            at -= 1
        }
        return nil
    }

    /// Many tools write UTF-8 without setting the flag for it, so the flag is not asked.
    private static func path(_ name: Data) -> String {
        String(data: name, encoding: .utf8) ?? String(data: name, encoding: .isoLatin1) ?? ""
    }
}

struct CRC32 {
    private static let table: [UInt32] = (0..<256).map { n in
        (0..<8).reduce(UInt32(n)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }

    private var state = ~UInt32(0)
    var value: UInt32 { ~state }

    mutating func add(_ data: Data) {
        var next = state
        Self.table.withUnsafeBufferPointer { table in
            data.withUnsafeBytes { for byte in $0 { next = table[Int((next ^ UInt32(byte)) & 0xFF)] ^ (next >> 8) } }
        }
        state = next
    }
}

private extension Data {
    /// Little endian. Callers check the range, except where a missing byte simply fails the signature.
    func u16(_ at: Int) -> Int { at >= 0 && at + 2 <= count ? Int(self[at]) | Int(self[at + 1]) << 8 : 0 }
    func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
}
