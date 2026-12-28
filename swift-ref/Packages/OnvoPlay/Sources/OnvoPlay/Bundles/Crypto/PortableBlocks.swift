#if !canImport(CommonCrypto) || !canImport(CryptoKit)
import Foundation

/// Cuts what arrives into blocks of 64 bytes, which is what both SHA-1 and SHA-256 work on.
struct BlockBuffer {
    private var rest: [UInt8] = []
    private var count = 0

    mutating func add(_ bytes: UnsafeRawBufferPointer, digest: (UnsafeRawBufferPointer, Int) -> Void) {
        count += bytes.count
        var bytes = bytes[...]
        if !rest.isEmpty {
            let missing = bytes.prefix(64 - rest.count)
            rest += missing
            bytes = bytes.dropFirst(missing.count)
            guard rest.count == 64 else { return }
            rest.withUnsafeBytes { digest($0, 1) }
            rest = []
        }
        let whole = bytes.count / 64
        digest(UnsafeRawBufferPointer(rebasing: bytes.prefix(whole * 64)), whole)
        rest += bytes.dropFirst(whole * 64)
    }

    /// What is left, with the end that both functions prescribe.
    func finish() -> [UInt8] {
        let padding = (119 - rest.count) % 64
        return rest + [0x80] + [UInt8](repeating: 0, count: padding) + withUnsafeBytes(of: UInt64(count * 8).bigEndian, Array.init)
    }
}
#endif
