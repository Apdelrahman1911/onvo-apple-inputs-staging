import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// The lowercase hex digest that names a game's release, an archive or an old bundle.
enum SHA256Digest {
    static func hex(_ data: Data) -> String {
        var hasher = SHA256Hasher()
        hasher.update(data)
        return hasher.finalize()
    }

    static func hex(encoding bytes: some Sequence<UInt8>) -> String {
        let digits = Array("0123456789abcdef".utf8)
        return String(decoding: bytes.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 15)]] }, as: UTF8.self)
    }

    static func isValid(_ digest: String) -> Bool {
        digest.utf8.count == 64 && digest.utf8.allSatisfy { (0x30 ... 0x39).contains($0) || (0x61 ... 0x66).contains($0) }
    }
}

/// SHA-256 of something that arrives in pieces.
struct SHA256Hasher {
    #if canImport(CryptoKit)
    private var state = SHA256()
    #else
    private var state = PortableSHA256()
    #endif

    mutating func update(_ bytes: some ContiguousBytes) {
        bytes.withUnsafeBytes { bytes in
            #if canImport(CryptoKit)
            state.update(bufferPointer: bytes)
            #else
            state.update(bytes)
            #endif
        }
    }

    func finalize() -> String { SHA256Digest.hex(encoding: state.finalize()) }
}
