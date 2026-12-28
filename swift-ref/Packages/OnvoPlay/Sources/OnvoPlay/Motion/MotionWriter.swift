/// Packs outgoing movement. Four streams per socket, each with the values sent last,
/// so a pose costs only what changed. Mirrors `MotionWriter` in packages/onvo/src/motion.ts.
struct MotionWriter {
    private struct Stream {
        let layout: MotionLayout
        var values: MotionLayout.Values
    }

    private var streams: [Stream] = []

    /// Nil when this value has to travel as JSON.
    mutating func encode(name: String, data: JSONValue, scope: String?, compact: Bool) -> [UInt8]? {
        // Compact data may use a full-precision stream. The reverse would round a signal.
        let known = streams.firstIndex {
            $0.layout.name == name && $0.layout.peer == scope && (compact || !$0.layout.compact)
        }
        do {
            guard let known else { return try open(name: name, data: data, scope: scope, compact: compact) }
            let values = try streams[known].layout.values(of: data)
            defer { streams[known].values = values }
            return Self.pack(streams[known].layout, values, id: known, previous: streams[known].values)
        } catch MotionLayout.Mismatch.needsDouble {
            return encode(name: name, data: data, scope: scope, compact: false)
        } catch {
            return nil
        }
    }

    private mutating func open(name: String, data: JSONValue, scope: String?, compact: Bool) throws -> [UInt8]? {
        guard streams.count < 4 else { return nil }
        let layout = try MotionLayout(name: name, peer: scope, compact: compact, shape: data)
        let header = try layout.definition()
        // Leave room for the seat the server puts in the header, and for the JSON form.
        guard header.count <= 960, data.encodedCount <= 1800 else { return nil }
        let values = try layout.values(of: data)
        let packet = Self.pack(layout, values, id: streams.count, header: header)
        streams.append(Stream(layout: layout, values: values))
        return packet
    }

    /// Tag, optional header, flag bits, optional change mask, numbers. Little-endian.
    private static func pack(_ layout: MotionLayout, _ values: MotionLayout.Values, id: Int,
                             previous: MotionLayout.Values? = nil, header: [UInt8]? = nil) -> [UInt8] {
        let fields = layout.fields
        var changed: UInt32 = 0
        var count = 0
        for index in 0..<fields where previous == nil || values.numbers[index] != previous!.numbers[index] {
            changed |= 1 << UInt32(index)
            count += 1
        }
        let width = layout.compact ? 4 : 8
        let maskBytes = (fields + 7) / 8
        let isDelta = previous != nil && (fields - count) * width > maskBytes

        var output: [UInt8] = []
        output.reserveCapacity(8 + (header?.count ?? 0) + fields * width)
        output.append((header != nil ? 0x80 : isDelta ? 0x40 : 0) | UInt8(id))
        if let header {
            append(UInt16(header.count), to: &output)
            output += header
        }
        for shift in stride(from: 0, to: layout.flags, by: 8) { output.append(UInt8(truncatingIfNeeded: values.flags >> UInt32(shift))) }
        if isDelta {
            for shift in stride(from: 0, to: fields, by: 8) { output.append(UInt8(truncatingIfNeeded: changed >> UInt32(shift))) }
        }
        for index in 0..<fields where !isDelta || changed >> UInt32(index) & 1 == 1 {
            if layout.compact {
                append(Float(values.numbers[index]).bitPattern, to: &output)
            } else {
                append(values.numbers[index].bitPattern, to: &output)
            }
        }
        return output
    }

    private static func append(_ value: some FixedWidthInteger, to output: inout [UInt8]) {
        withUnsafeBytes(of: value.littleEndian) { output.append(contentsOf: $0) }
    }
}
