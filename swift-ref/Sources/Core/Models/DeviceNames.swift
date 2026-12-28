import Foundation

/// What to call a session in Devices and sessions. Nil means "unknown device".
enum DeviceNames {
    enum Kind: Sendable, Equatable { case phone, tablet, computer, other }

    struct Label: Sendable, Equatable {
        var kind: Kind
        /// "iPhone 15 Pro", "Chrome · macOS". Nil: use the translated fallback for `kind`.
        var name: String?
    }

    static func label(platform: String?, model: String?) -> Label {
        let model = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if model.hasPrefix("Mozilla/") { return browser(model) }
        switch platform {
        case "ios":
            let name = marketing[model] ?? (model.contains(",") ? (model.hasPrefix("iPad") ? "iPad" : "iPhone") : model)
            return Label(kind: name.hasPrefix("iPad") ? .tablet : .phone, name: name.isEmpty ? "iPhone" : name)
        case "android": return Label(kind: .phone, name: model.isEmpty ? nil : model)
        case "web": return Label(kind: .computer, name: model.isEmpty ? nil : model)
        default: return Label(kind: .other, name: model.isEmpty ? nil : model)
        }
    }

    /// The web stores only the first 100 characters of its user agent, which
    /// often cuts the browser's own token. Match what is left of it.
    private static func browser(_ agent: String) -> Label {
        let system: (String, Kind)? = [
            ("iPhone", "iPhone", Kind.phone), ("iPad", "iPad", .tablet), ("Android", "Android", .phone),
            ("Macintosh", "macOS", .computer), ("Windows", "Windows", .computer), ("Linux", "Linux", .computer),
        ].first { agent.contains($0.0) }.map { ($0.1, $0.2) }
        let tail = agent.range(of: "like Gecko) ").map { String(agent[$0.upperBound...]) } ?? ""
        func cut(_ token: String) -> Bool { !tail.isEmpty && (tail.hasPrefix(token) || token.hasPrefix(tail)) }
        let name: String? =
            agent.contains("Edg") ? "Edge"
            : agent.contains("Firefox") || cut("FxiOS") ? "Firefox"
            : cut("Chrome") || cut("CriOS") ? "Chrome"
            : cut("Version") || agent.contains("Safari") ? "Safari"
            : nil
        let text = [name, system?.0].compactMap { $0 }.joined(separator: " · ")
        return Label(kind: system?.1 ?? .computer, name: text.isEmpty ? nil : text)
    }

    /// Phones that can run iOS 17 or later. Anything newer reads "iPhone".
    static let marketing: [String: String] = [
        "iPhone11,2": "iPhone XS", "iPhone11,4": "iPhone XS Max", "iPhone11,6": "iPhone XS Max", "iPhone11,8": "iPhone XR",
        "iPhone12,1": "iPhone 11", "iPhone12,3": "iPhone 11 Pro", "iPhone12,5": "iPhone 11 Pro Max", "iPhone12,8": "iPhone SE",
        "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12", "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13", "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max",
        "iPhone14,6": "iPhone SE", "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max", "iPhone15,4": "iPhone 15", "iPhone15,5": "iPhone 15 Plus",
        "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max",
        "iPhone17,3": "iPhone 16", "iPhone17,4": "iPhone 16 Plus", "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max",
        "iPhone17,5": "iPhone 16e", "iPhone18,3": "iPhone 17", "iPhone18,1": "iPhone 17 Pro", "iPhone18,2": "iPhone 17 Pro Max",
        "iPhone18,4": "iPhone Air",
    ]
}
