/// A page that sends anything but honest messages. The same seed always sends the same ones.
struct HostilePage: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    /// SplitMix64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ value >> 30) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ value >> 27) &* 0x94D0_49BB_1331_11EB
        return value ^ value >> 31
    }

    private mutating func pick<Choices: Collection>(_ choices: Choices) -> Choices.Element { choices.randomElement(using: &self)! }
    private mutating func chance(_ percent: Int) -> Bool { Int.random(in: 0 ..< 100, using: &self) < percent }

    private static let types = [
        "ready", "failure", "room", "chat", "profile", "positions", "signal", "sync", "storage", "event", "save", "view", "ack",
        "constructor", "__proto__", "",
    ]
    private static let names = [
        "id", "type", "session", "payload", "version", "to", "groupScope", "name", "seat", "positions", "op", "key", "value", "revision",
        "scope", "collection", "data", "me", "other", "graphics", "hasLook", "__proto__", "constructor", "toString", "length", "",
    ]
    private static let scalars = [
        "null", "true", "false", "0", "-0", "1", "-1", "1.5", "1e999", "-1e999", "1e-999", "9007199254740991", "9007199254740992",
        "-9223372036854775809", "18446744073709551616", "0.1e1", #""""#, #""me""#, #""other""#, #""@group""#, #""@group:s2""#, #""host""#,
        #""s1""#, #""s2""#, #""play""#, #""sync.car""#, #""../../etc""#, #""room""#, #""coats""#, #""plans""#, #""list""#, #""get""#, #""set""#,
        #""delete""#, #""sharedGet""#, #""308996c1-67b6-487a-bed3-f2bc676182c1""#, #""\ud800""#, #""\u0000""#, #""\udc00\ud800é🎮""#,
        "NaN", "Infinity", "undefined", "01", "+1", ".5", "'x'", "\"\u{1}\"",
    ]

    /// Any JSON, and now and then something that is not.
    private mutating func value(_ depth: Int = 0) -> String {
        if depth < 4, chance(30) {
            let count = Int.random(in: 0 ... 4, using: &self)
            if chance(50) { return "[" + (0 ..< count).map { _ in value(depth + 1) }.joined(separator: ",") + "]" }
            return "{" + (0 ..< count).map { _ in "\"\(pick(Self.names))\":\(value(depth + 1))" }.joined(separator: ",") + "}"
        }
        if chance(1) {
            let levels = pick([63, 64, 65, 5000])
            return String(repeating: "[", count: levels) + String(repeating: "]", count: levels)
        }
        if chance(1) { return "\"" + String(repeating: pick(["x", "é", #"\u0041"#]), count: pick([64, 8190, 40_000])) + "\"" }
        if chance(1) { return String(repeating: "9", count: 20_000) }
        return pick(Self.scalars)
    }

    /// - Parameter sessions: the current session and some that are not.
    mutating func message(sessions: [String]) -> String {
        if chance(5) { return value() }
        // Correct apart from what is in it, so that enough gets past the first checks.
        if chance(10) {
            let type = pick(["event", "save", "storage", "signal"])
            return #"{"id":\#(pick(1 ... 9999)),"type":"\#(type)","session":"\#(sessions[0])","version":0,\#(plausible())}"#
        }
        var fields: [String] = []
        if chance(97) { fields.append(#""type":"\#(pick(Self.types))""#) }
        if chance(90) { fields.append(#""session":"\#(pick(sessions))""#) }
        if chance(70) { fields.append(#""id":\#(chance(85) ? String(Int.random(in: 1 ... 9999, using: &self)) : value())"#) }
        for name in ["payload", "version", "to", "groupScope", "name", "seat", "positions"] where chance(50) {
            fields.append(chance(40) && name == "payload" ? plausible() : #""\#(name)":\#(value())"#)
        }
        if chance(20) { fields.append(#""\#(pick(Self.names))":\#(value())"#) }
        fields.shuffle(using: &self)
        let text = "{" + fields.joined(separator: ",") + "}"
        return chance(5) ? damaged(text) : text
    }

    /// Payloads close enough to pass the first checks.
    private mutating func plausible() -> String {
        chance(50)
            ? #""payload":{"data":\#(value()),"to":\#(pick(["null", "\"@group\"", "\"other\"", "{}"])),"groupScope":"\#(pick(["s1", "s2", "s3"]))"}"#
            : #""payload":{"op":"\#(pick(["list", "get", "set", "delete", "sharedGet"]))","key":"map","value":\#(value()),"revision":\#(value()),"scope":\#(pick(["\"room\"", "null", "7"])),"collection":"\#(pick(["coats", "plans", "x"]))","groupScope":"s1"}"#
    }

    private mutating func damaged(_ text: String) -> String {
        var bytes = Array(text.utf8)
        switch pick(0 ..< 3) {
        case 0: bytes.removeLast(Int.random(in: 1 ... bytes.count, using: &self))
        case 1: bytes[pick(bytes.indices)] = UInt8.random(in: 0 ... 255, using: &self)
        default: bytes.insert(contentsOf: Array(pick(Self.scalars).utf8), at: pick(bytes.indices))
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
