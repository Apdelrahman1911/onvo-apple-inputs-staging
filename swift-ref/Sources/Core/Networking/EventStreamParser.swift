import Foundation

/// One message of a `text/event-stream` answer.
struct ServerEvent: Equatable, Sendable {
    /// `message` when the server gave no name.
    var name = "message"
    var data: String
    /// Only set when this event had an `id` line of its own.
    var id: String?
}

/// Reads server-sent events from bytes that arrive in any portions.
///
/// `URLSession.AsyncBytes.lines` can not do this: it skips empty lines, and an empty line
/// is what ends an event.
struct EventStreamParser {
    enum Output: Equatable, Sendable {
        case event(ServerEvent)
        /// Servers send comments to show that a quiet connection is alive.
        case comment(String)
        /// How long the server wants a client to wait before it connects again.
        case retry(Duration)
    }

    struct TooLong: Error {}

    /// The largest event, and the largest line, in bytes.
    private let limit: Int
    private var line: [UInt8] = []
    private var isFirstLine = true
    /// The last byte was a CR. An LF right after it belongs to the same line ending.
    private var endedWithCR = false

    private var name = ""
    private var data: [String] = []
    private var dataBytes = 0
    private var id: String?

    init(limit: Int = 64 * 1024) {
        self.limit = limit
    }

    mutating func feed(_ bytes: some Sequence<UInt8>) throws -> [Output] {
        var outputs: [Output] = []
        for byte in bytes {
            let continuesCRLF = endedWithCR && byte == 0x0A
            endedWithCR = byte == 0x0D
            if continuesCRLF { continue }

            guard byte == 0x0A || byte == 0x0D else {
                guard line.count < limit else { throw TooLong() }
                line.append(byte)
                continue
            }
            if let output = try endLine() { outputs.append(output) }
            line.removeAll(keepingCapacity: true)
        }
        return outputs
    }

    private mutating func endLine() throws -> Output? {
        if isFirstLine {
            isFirstLine = false
            if line.starts(with: [0xEF, 0xBB, 0xBF]) { line.removeFirst(3) }
        }
        guard let first = line.first else { return endEvent() }
        guard let colon = line.firstIndex(of: 0x3A) else { return try field(text(line[...]), "") }

        var value = line[(colon + 1)...]
        if value.first == 0x20 { value = value.dropFirst() }
        if first == 0x3A { return .comment(text(value)) }
        return try field(text(line[..<colon]), text(value))
    }

    private mutating func field(_ field: String, _ value: String) throws -> Output? {
        switch field {
        case "event":
            name = value
        case "data":
            dataBytes += value.utf8.count + 1
            guard dataBytes <= limit else { throw TooLong() }
            data.append(value)
        case "id" where !value.contains("\0"):
            id = value
        case "retry":
            guard !value.isEmpty, value.utf8.allSatisfy({ (0x30...0x39).contains($0) }), let wait = Int(value) else { return nil }
            return .retry(.milliseconds(wait))
        default:
            break
        }
        return nil
    }

    /// An event without data is not an event.
    private mutating func endEvent() -> Output? {
        defer {
            name = ""
            data = []
            dataBytes = 0
            id = nil
        }
        guard !data.isEmpty else { return nil }
        return .event(ServerEvent(name: name.isEmpty ? "message" : name, data: data.joined(separator: "\n"), id: id))
    }

    private func text(_ bytes: ArraySlice<UInt8>) -> String { String(decoding: bytes, as: UTF8.self) }
}
