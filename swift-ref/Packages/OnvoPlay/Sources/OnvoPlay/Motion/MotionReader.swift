/// Unpacks movement from the room. Mirrors the downstream half of `MotionReader`
/// in packages/onvo/src/motion.ts.
struct MotionReader {
    struct Sample: Sendable, Equatable {
        /// The seat it came from.
        let from: String
        let name: String
        let data: RawJSON
    }

    private struct Stream {
        let layout: MotionLayout
        var values: MotionLayout.Values
    }

    private var streams: [Int: Stream] = [:]

    /// Reads one packet with up to 64 samples. After an error the streams of both sides no
    /// longer agree, so the socket has to be dropped. Samples before the damage are delivered.
    mutating func read(_ bytes: [UInt8], receive: (Sample) -> Void) throws {
        guard (1...16_384).contains(bytes.count) else { throw MotionError.invalid }
        var input = ByteReader(bytes)
        var items = 0
        while !input.isAtEnd {
            items += 1
            guard items <= 64 else { throw MotionError.invalid }
            let tag = try input.byte()
            let id = Int(tag & 0x3F)
            let isDelta = tag & 0x40 != 0
            var stream = streams[id]
            if tag & 0x80 != 0 {
                guard !isDelta else { throw MotionError.invalid }
                let layout = try Self.readLayout(&input)
                stream = Stream(layout: layout, values: .init(numbers: Array(repeating: 0, count: layout.fields)))
            }
            guard var stream else { throw MotionError.invalid }
            stream.values = try Self.readValues(&input, stream, isDelta: isDelta)
            streams[id] = stream
            receive(Sample(from: stream.layout.peer ?? "", name: stream.layout.name, data: stream.layout.json(stream.values)))
        }
    }

    private static func readLayout(_ input: inout ByteReader) throws -> MotionLayout {
        let length = Int(try input.integer(UInt16.self))
        guard length <= 1024 else { throw MotionError.invalid }
        let bytes = try input.take(length)
        let text = String(decoding: bytes, as: UTF8.self)
        // Decoding replaces damaged UTF-8, which is not what the sender meant.
        guard text.utf8.elementsEqual(bytes), case .array(let header)? = try? JSONValue(parsing: text), header.count == 4,
              let name = header[0].string, let peer = header[1].string, RoomRules.isSeat(peer),
              let compact = header[2].bool else { throw MotionError.invalid }
        return try MotionLayout(name: name, peer: peer, compact: compact, shape: header[3])
    }

    private static func readValues(_ input: inout ByteReader, _ stream: Stream, isDelta: Bool) throws -> MotionLayout.Values {
        let layout = stream.layout
        var values = stream.values
        values.flags = try input.bits(layout.flags)
        let changed = isDelta ? try input.bits(layout.fields) : .max
        for index in 0..<layout.fields where changed >> UInt32(index) & 1 == 1 {
            let number = layout.compact
                ? Double(Float(bitPattern: try input.integer(UInt32.self)))
                : Double(bitPattern: try input.integer(UInt64.self))
            guard number.isFinite else { throw MotionError.invalid }
            values.numbers[index] = number
        }
        return values
    }
}

private struct ByteReader {
    private let bytes: [UInt8]
    private var position = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    var isAtEnd: Bool { position == bytes.count }

    mutating func take(_ count: Int) throws -> ArraySlice<UInt8> {
        guard count <= bytes.count - position else { throw MotionError.invalid }
        defer { position += count }
        return bytes[position..<position + count]
    }

    mutating func byte() throws -> UInt8 {
        try take(1).first!
    }

    mutating func integer<Value: FixedWidthInteger>(_: Value.Type) throws -> Value {
        try take(Value.bitWidth / 8).reversed().reduce(0) { $0 << 8 | Value($1) }
    }

    /// A mask of `width` bits in as few bytes as possible. Unused bits must be zero.
    mutating func bits(_ width: Int) throws -> UInt32 {
        let mask = try take((width + 7) / 8).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        guard mask >> UInt64(width) == 0 else { throw MotionError.invalid }
        return UInt32(mask)
    }
}
