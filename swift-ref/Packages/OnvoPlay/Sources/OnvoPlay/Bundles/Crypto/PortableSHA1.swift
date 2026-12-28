#if !canImport(CommonCrypto)
import Foundation

/// RFC 2104 over SHA-1, for the platforms the tests run on that have no CommonCrypto.
struct HMACSHA1 {
    private var inner = PortableSHA1()
    private var outer = PortableSHA1()

    /// - Parameter key: at most one block of 64 bytes, which is all the archive needs.
    init(key: [UInt8]) {
        let padded = key + [UInt8](repeating: 0, count: 64 - key.count)
        inner.update(padded.map { $0 ^ 0x36 })
        outer.update(padded.map { $0 ^ 0x5C })
    }

    mutating func update(_ bytes: [UInt8]) { inner.update(bytes) }

    func finalize() -> [UInt8] {
        var outer = outer
        outer.update(inner.finalize())
        return outer.finalize()
    }
}

/// FIPS 180-4.
private struct PortableSHA1 {
    private var state: [UInt32] = [0x6745_2301, 0xEFCD_AB89, 0x98BA_DCFE, 0x1032_5476, 0xC3D2_E1F0]
    private var blocks = BlockBuffer()

    mutating func update(_ bytes: [UInt8]) {
        bytes.withUnsafeBytes { bytes in blocks.add(bytes) { Self.digest($0, count: $1, into: &state) } }
    }

    func finalize() -> [UInt8] {
        var state = state
        blocks.finish().withUnsafeBytes { Self.digest($0, count: $0.count / 64, into: &state) }
        return state.flatMap { word in withUnsafeBytes(of: word.bigEndian, Array.init) }
    }

    private static func digest(_ bytes: UnsafeRawBufferPointer, count: Int, into state: inout [UInt32]) {
        func rotate(_ value: UInt32, _ count: UInt32) -> UInt32 { value << count | value >> (32 - count) }
        withUnsafeTemporaryAllocation(of: UInt32.self, capacity: 80) { schedule in
            for block in 0 ..< count {
                for index in 0 ..< 16 {
                    schedule[index] = bytes.loadUnaligned(fromByteOffset: block * 64 + index * 4, as: UInt32.self).bigEndian
                }
                for index in 16 ..< 80 {
                    schedule[index] = rotate(schedule[index - 3] ^ schedule[index - 8] ^ schedule[index - 14] ^ schedule[index - 16], 1)
                }
                var (a, b, c, d, e) = (state[0], state[1], state[2], state[3], state[4])
                for index in 0 ..< 80 {
                    let (choice, constant): (UInt32, UInt32) = switch index {
                    case ..<20: (b & c | ~b & d, 0x5A82_7999)
                    case ..<40: (b ^ c ^ d, 0x6ED9_EBA1)
                    case ..<60: (b & c | b & d | c & d, 0x8F1B_BCDC)
                    default: (b ^ c ^ d, 0xCA62_C1D6)
                    }
                    let next = rotate(a, 5) &+ choice &+ e &+ constant &+ schedule[index]
                    (e, d, c, b, a) = (d, c, rotate(b, 30), a, next)
                }
                state[0] &+= a
                state[1] &+= b
                state[2] &+= c
                state[3] &+= d
                state[4] &+= e
            }
        }
    }
}
#endif
