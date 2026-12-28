import Foundation

/// Which countries can write to the viewer.
struct CountryRule: Codable, Sendable, Equatable {
    enum Mode: String, CaseIterable, Codable, Sendable { case all, same, allow, block, none }

    /// Direct messages and questions have a rule each. The raw value is the wire key.
    enum Channel: String, CaseIterable, Sendable { case direct = "dm_countries", questions = "question_countries" }

    static let maxCountries = 249

    var mode: Mode
    /// ISO codes of two letters. Only `allow` and `block` use them.
    var countries: [String] = []

    var usesList: Bool { mode == .allow || mode == .block }
    var isValid: Bool { !usesList || !countries.isEmpty }
    /// The server refuses duplicates, and a list where the mode has no use for one.
    var wire: CountryRule { CountryRule(mode: mode, countries: usesList ? Array(Set(countries)).sorted() : []) }

    /// Nil when the section has no rule. The server lets nobody through a rule it can not
    /// read, so that shows as "nobody" here too.
    init?(_ section: AnyCodable?, channel: Channel) {
        guard let raw = section?.value.object?[channel.rawValue] else { return nil }
        let fields = raw.object
        guard let mode = fields?["mode"]?.string.flatMap(Mode.init) else { self.init(mode: .none); return }
        self.init(mode: mode, countries: fields?["countries"]?.array?.compactMap(\.string) ?? [])
    }

    init(mode: Mode, countries: [String] = []) {
        self.mode = mode
        self.countries = countries
    }
}
