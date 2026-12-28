/// The fixed form of one movement stream: which values change, and what stays constant.
/// Mirrors `compile` in packages/onvo/src/motion.ts.
struct MotionLayout: Sendable {
    /// Flags and numbers that filled a layout once.
    struct Values: Sendable {
        var numbers: [Double]
        var flags: UInt32 = 0
    }

    enum Mismatch: Error {
        case shape
        /// The value does not survive 32 bits: a large integer or an overflow.
        case needsDouble
    }

    let name: String
    /// The sending seat, or the group scope of an outgoing stream.
    let peer: String?
    let compact: Bool
    private(set) var fields = 0
    private(set) var flags = 0
    private var root = Node.constant(.null)

    private indirect enum Node: Sendable {
        case number(Int)
        case flag(Int)
        case constant(JSONValue)
        case array([Node])
        case object([(key: JSONString, node: Node)])
    }

    /// Throws `MotionError.invalid` for a shape the binary form does not cover.
    init(name: String, peer: String?, compact: Bool, shape: JSONValue) throws {
        guard RoomRules.isEventName(name) else { throw MotionError.invalid }
        self.name = name
        self.peer = peer
        self.compact = compact
        var nodes = 0
        root = try compile(shape, depth: 0, nodes: &nodes)
        guard fields > 0 || flags > 0 else { throw MotionError.invalid }
    }

    private mutating func compile(_ value: JSONValue, depth: Int, nodes: inout Int) throws -> Node {
        nodes += 1
        guard nodes <= 64, depth <= 5 else { throw MotionError.invalid }
        switch value {
        case .number:
            guard fields < 32 else { throw MotionError.invalid }
            defer { fields += 1 }
            return .number(fields)
        case .bool:
            guard flags < 32 else { throw MotionError.invalid }
            defer { flags += 1 }
            return .flag(flags)
        case .null:
            return .constant(value)
        case .string(let text):
            guard text.utf16Count <= 64 else { throw MotionError.invalid }
            return .constant(value)
        case .array(let items):
            guard items.count <= 32 else { throw MotionError.invalid }
            return .array(try items.map { try compile($0, depth: depth + 1, nodes: &nodes) })
        case .object(let members):
            return .object(try members.map { member in
                guard Self.isKey(member.key.escaped) else { throw MotionError.invalid }
                return (member.key, try compile(member.value, depth: depth + 1, nodes: &nodes))
            })
        }
    }

    /// `/^[a-zA-Z_][a-zA-Z0-9_]{0,47}$/`, without names that reach a JavaScript prototype.
    private static func isKey(_ name: String) -> Bool {
        let bytes = name.utf8
        guard (1...48).contains(bytes.count), let first = bytes.first, !JSONByte.isDigit(first),
              bytes.allSatisfy({ RoomRules.isAlphanumeric($0) || $0 == UInt8(ascii: "_") }) else { return false }
        return !["constructor", "prototype", "__proto__"].contains(name)
    }

    // MARK: Reading a value into the layout

    func values(of value: JSONValue) throws -> Values {
        var values = Values(numbers: Array(repeating: 0, count: fields))
        try read(value, into: root, &values)
        return values
    }

    private func read(_ value: JSONValue, into node: Node, _ output: inout Values) throws {
        switch (node, value) {
        case (.number(let index), .number(let number)):
            guard number.isFinite else { throw Mismatch.shape }
            guard compact else { return output.numbers[index] = number }
            let rounded = Double(Float(number))
            // Never turn an integer ID or a millisecond timestamp into another integer.
            guard rounded.isFinite, rounded == number || number != number.rounded(.towardZero) else {
                throw Mismatch.needsDouble
            }
            output.numbers[index] = rounded
        case (.flag(let index), .bool(let isSet)):
            if isSet { output.flags |= 1 << UInt32(index) }
        case (.constant(let constant), _):
            guard constant == value else { throw Mismatch.shape }
        case (.array(let nodes), .array(let items)):
            guard nodes.count == items.count else { throw Mismatch.shape }
            for (node, item) in zip(nodes, items) { try read(item, into: node, &output) }
        case (.object(let nodes), .object(let members)):
            guard nodes.count == members.count else { throw Mismatch.shape }
            for (index, (key, node)) in nodes.enumerated() {
                // The order is nearly always the same as before.
                let member = members[index].key == key ? members[index] : members.first { $0.key == key }
                guard let member else { throw Mismatch.shape }
                try read(member.value, into: node, &output)
            }
        default:
            throw Mismatch.shape
        }
    }

    // MARK: Writing values as JSON

    func json(_ values: Values) -> RawJSON {
        var output: [UInt8] = []
        write(root, values, to: &output)
        return RawJSON(trusted: String(decoding: output, as: UTF8.self))
    }

    private func write(_ node: Node, _ values: Values, to output: inout [UInt8]) {
        switch node {
        case .number(let index):
            let number = values.numbers[index]
            // The packet keeps the sign of a zero, which decides angles, and so does the page's parser.
            if number == 0, number.sign == .minus { output.append(JSONByte.minus) }
            JSONNumber.append(number, to: &output)
        case .flag(let index): JSONValue.bool(values.flags >> UInt32(index) & 1 == 1).append(to: &output)
        case .constant(let value): value.append(to: &output)
        case .array(let nodes):
            output.append(JSONByte.openArray)
            for (index, node) in nodes.enumerated() {
                if index > 0 { output.append(JSONByte.comma) }
                write(node, values, to: &output)
            }
            output.append(JSONByte.closeArray)
        case .object(let nodes):
            output.append(JSONByte.openObject)
            for (index, (key, node)) in nodes.enumerated() {
                if index > 0 { output.append(JSONByte.comma) }
                key.appendQuoted(to: &output)
                output.append(JSONByte.colon)
                write(node, values, to: &output)
            }
            output.append(JSONByte.closeObject)
        }
    }

    /// The header that announces this layout: name, peer, precision and an empty shape.
    func definition() throws -> [UInt8] {
        let shape = json(Values(numbers: Array(repeating: 0, count: fields)))
        let header = RawJSON.array([RawJSON(name), peer.map { RawJSON($0) } ?? .null, RawJSON(compact), shape])
        guard header.byteCount <= 1024 else { throw MotionError.invalid }
        return Array(header.text.utf8)
    }
}

enum MotionError: Error { case invalid }
