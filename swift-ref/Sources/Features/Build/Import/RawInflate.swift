import Compression
import Foundation

/// Unpacks one entry of an archive with the system's own library.
enum RawInflate {
    private static let pieceBytes = 256 * 1024

    static func unpack(_ packed: Data, take: (Data) throws -> Void) throws {
        var rest = packed
        let filter = try InputFilter<Data>(.decompress, using: .zlib) { count in
            defer { rest = rest.dropFirst(count) }
            return rest.isEmpty ? nil : rest.prefix(count)
        }
        while let piece = try filter.readData(ofLength: pieceBytes), !piece.isEmpty { try take(piece) }
    }
}
