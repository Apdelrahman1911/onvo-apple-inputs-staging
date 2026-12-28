import Foundation

/// Encryption and authentication of one archive. Both directions are the same work: the
/// data is combined with a key stream, and the code covers the encrypted side.
struct ArchiveCipher {
    /// Tells a wrong key before any work is done.
    let verifier: [UInt8]
    private let blocks: AES256
    private var code: HMACSHA1
    /// The number of the next block of the key stream.
    private var counter: UInt64 = 1

    init(key: String, salt: [UInt8]) throws {
        let bytes = PBKDF2.key(password: Array(key.utf8), salt: salt, rounds: ArchiveFormat.keyRounds,
                               count: 64 + ArchiveFormat.verifierBytes)
        blocks = try AES256(key: Array(bytes[..<32]))
        code = HMACSHA1(key: Array(bytes[32 ..< 64]))
        verifier = Array(bytes[64...])
    }

    /// - Parameter chunk: a multiple of 16 bytes, except for the last one.
    mutating func decrypt(_ chunk: inout [UInt8]) throws {
        code.update(chunk)
        try combineWithKeyStream(&chunk)
    }

    mutating func encrypt(_ chunk: inout [UInt8]) throws {
        try combineWithKeyStream(&chunk)
        code.update(chunk)
    }

    /// The code of everything so far.
    func finish() -> [UInt8] { Array(code.finalize().prefix(ArchiveFormat.codeBytes)) }

    /// The common libraries count these blocks from the other end, so the counters are encrypted here.
    private mutating func combineWithKeyStream(_ chunk: inout [UInt8]) throws {
        // Nothing is left for the last piece when a game ends with a whole one.
        guard !chunk.isEmpty else { return }
        let count = (chunk.count + 15) / 16
        var counters = [UInt64](repeating: 0, count: count * 2)
        for index in 0 ..< count { counters[index * 2] = (counter + UInt64(index)).littleEndian }
        counter += UInt64(count)
        let stream = try counters.withUnsafeBytes { try blocks.encrypt($0) }
        chunk.withUnsafeMutableBytes { bytes in
            stream.withUnsafeBytes { stream in
                let words = bytes.count / 8
                for index in 0 ..< words {
                    let offset = index * 8
                    let word = bytes.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                        ^ stream.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                    bytes.storeBytes(of: word, toByteOffset: offset, as: UInt64.self)
                }
                for index in words * 8 ..< bytes.count { bytes[index] ^= stream[index] }
            }
        }
    }
}

/// RFC 8018 with HMAC-SHA1.
enum PBKDF2 {
    static func key(password: [UInt8], salt: [UInt8], rounds: Int, count: Int) -> [UInt8] {
        let start = HMACSHA1(key: password)
        func code(_ text: [UInt8]) -> [UInt8] {
            var code = start
            code.update(text)
            return code.finalize()
        }
        var key: [UInt8] = []
        var block: UInt32 = 1
        while key.count < count {
            var last = code(salt + withUnsafeBytes(of: block.bigEndian, Array.init))
            var sum = last
            for _ in 1 ..< rounds {
                last = code(last)
                for index in sum.indices { sum[index] ^= last[index] }
            }
            key += sum
            block += 1
        }
        return Array(key[..<count])
    }
}
