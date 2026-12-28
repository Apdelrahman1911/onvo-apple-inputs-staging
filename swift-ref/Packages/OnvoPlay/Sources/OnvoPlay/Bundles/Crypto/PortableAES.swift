#if !canImport(CommonCrypto)
import Foundation

/// FIPS 197, for the platforms the tests run on that have no CommonCrypto. It takes no care
/// against attackers who measure its time, so it must never serve a real person.
final class AES256 {
    private static let box: [UInt8] = {
        var box = [UInt8](repeating: 0x63, count: 256)
        // Walks through all field elements and their inverses at the same time.
        var element: UInt8 = 1, inverse: UInt8 = 1
        repeat {
            element ^= double(element)
            for shift in [1, 2, 4] { inverse ^= inverse << shift }
            if inverse & 0x80 != 0 { inverse ^= 0x09 }
            func rotated(_ count: UInt8) -> UInt8 { inverse << count | inverse >> (8 - count) }
            box[Int(element)] = inverse ^ rotated(1) ^ rotated(2) ^ rotated(3) ^ rotated(4) ^ 0x63
        } while element != 1
        return box
    }()

    /// What substitution and the mixing of a column do to its first byte.
    private static let table: [UInt32] = box.map { value in
        let twice = double(value)
        return UInt32(twice) | UInt32(value) << 8 | UInt32(value) << 16 | UInt32(twice ^ value) << 24
    }

    private let schedule: [UInt32]

    init(key: [UInt8]) throws {
        guard key.count == 32 else { throw PlayError("unavailable") }
        var words = (0 ..< 8).map { index in key[index * 4 ..< index * 4 + 4].reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) } }
        var round: UInt8 = 1
        for index in 8 ..< 60 {
            var word = words[index - 1]
            if index % 8 == 0 {
                word = Self.substitute(word >> 8 | word << 24) ^ UInt32(round)
                round = Self.double(round)
            } else if index % 8 == 4 {
                word = Self.substitute(word)
            }
            words.append(words[index - 8] ^ word)
        }
        schedule = words
    }

    /// - Parameter blocks: a multiple of 16 bytes.
    func encrypt(_ blocks: UnsafeRawBufferPointer) throws -> [UInt8] {
        var output = [UInt8](repeating: 0, count: blocks.count)
        output.withUnsafeMutableBytes { output in
            schedule.withUnsafeBufferPointer { schedule in
                Self.table.withUnsafeBufferPointer { table in
                    Self.box.withUnsafeBufferPointer { box in
                        for start in stride(from: 0, to: blocks.count, by: 16) {
                            Self.encrypt(blocks, output, start, schedule, table, box)
                        }
                    }
                }
            }
        }
        return output
    }

    private static func encrypt(_ input: UnsafeRawBufferPointer, _ output: UnsafeMutableRawBufferPointer, _ start: Int,
                                _ schedule: UnsafeBufferPointer<UInt32>, _ table: UnsafeBufferPointer<UInt32>,
                                _ box: UnsafeBufferPointer<UInt8>) {
        func load(_ column: Int) -> UInt32 {
            UInt32(littleEndian: input.loadUnaligned(fromByteOffset: start + column * 4, as: UInt32.self)) ^ schedule[column]
        }
        var (a, b, c, d) = (load(0), load(1), load(2), load(3))
        func mixed(_ w: UInt32, _ x: UInt32, _ y: UInt32, _ z: UInt32, _ key: Int) -> UInt32 {
            let first = table[Int(w & 255)], second = table[Int(x >> 8 & 255)]
            let third = table[Int(y >> 16 & 255)], fourth = table[Int(z >> 24)]
            return first ^ (second << 8 | second >> 24) ^ (third << 16 | third >> 16) ^ (fourth << 24 | fourth >> 8) ^ schedule[key]
        }
        for round in 1 ..< 14 {
            let key = round * 4
            (a, b, c, d) = (mixed(a, b, c, d, key), mixed(b, c, d, a, key + 1), mixed(c, d, a, b, key + 2), mixed(d, a, b, c, key + 3))
        }
        func last(_ w: UInt32, _ x: UInt32, _ y: UInt32, _ z: UInt32, _ column: Int) {
            let low = UInt32(box[Int(w & 255)]) | UInt32(box[Int(x >> 8 & 255)]) << 8
            let high = UInt32(box[Int(y >> 16 & 255)]) << 16 | UInt32(box[Int(z >> 24)]) << 24
            output.storeBytes(of: ((low | high) ^ schedule[56 + column]).littleEndian, toByteOffset: start + column * 4, as: UInt32.self)
        }
        last(a, b, c, d, 0)
        last(b, c, d, a, 1)
        last(c, d, a, b, 2)
        last(d, a, b, c, 3)
    }

    private static func substitute(_ word: UInt32) -> UInt32 {
        (0 ..< 4).reduce(0) { $0 | UInt32(box[Int(word >> ($1 * 8) & 255)]) << ($1 * 8) }
    }

    private static func double(_ value: UInt8) -> UInt8 { value << 1 ^ (value & 0x80 != 0 ? 0x1B : 0) }
}
#endif
