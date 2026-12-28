import Foundation

/// Counts and times as the web client prints them, in the language of the app. Every language uses
/// the digits 0 to 9, whatever the region of the device would prefer.
enum OnvoFormat {
    // MARK: Counts

    /// 999, 1K, 1.2K, 12.3K, 2M. Languages with a short form of their own use it: 1,2 mil, 1.2万.
    static func compact(_ value: Int, in language: AppLocale = .current) -> String {
        guard [.en, .ar].contains(language) else {
            return value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(language.format()))
        }
        func short(_ tenths: Int, _ unit: String) -> String {
            tenths % 10 == 0 ? "\(tenths / 10)\(unit)" : "\(tenths / 10).\(tenths % 10)\(unit)"
        }
        switch value {
        case ..<1000: return String(value)
        // Above that it would read 1000K.
        case ..<999_950: return value % 1000 < 100 ? "\(value / 1000)K" : short((value + 50) / 100, "K")
        default: return short((value + 50_000) / 100_000, "M")
        }
    }

    /// 1,234,567.
    static func grouped(_ value: Int, in language: AppLocale = .current) -> String {
        // Arabic text shows numbers the English way, like the web client.
        value.formatted(.number.locale((language == .ar ? .en : language).format()))
    }

    /// 4.7 or 4,7, always with one decimal.
    static func average(_ value: Double, in language: AppLocale = .current) -> String {
        ((value * 10).rounded(.toNearestOrAwayFromZero) / 10)
            .formatted(.number.precision(.fractionLength(1)).locale((language == .ar ? .en : language).format()))
    }

    /// 640 KB, 12.3 MB, 12,3 Mo. Units of a thousand, like in the Files app.
    static func bytes(_ count: Int, in language: AppLocale = .current) -> String {
        let steps: [(size: Double, unit: UnitInformationStorage)] = [(1_000_000, .megabytes), (1000, .kilobytes), (1, .bytes)]
        let step = steps.first { Double(count) >= $0.size } ?? steps[2]
        let value = Measurement(value: (Double(count) / step.size * 10).rounded() / 10, unit: step.unit)
        return value.formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                            numberFormatStyle: .number.precision(.fractionLength(0...1))).locale(language.format()))
            .replacingOccurrences(of: "kB", with: "KB").replacingOccurrences(of: "byte", with: "B")
    }

    /// "Arabic, English", with the comma of the language.
    static func list(_ parts: [String], in language: AppLocale = .current) -> String {
        let comma = language.isRTL ? "، " : ["ja", "zh"].contains(language.base) ? "、" : ", "
        return parts.joined(separator: comma)
    }

    /// Keeps "1–8" and "2 / 7" in this order inside Arabic text.
    static func leftToRight(_ text: String) -> String { "\u{2066}" + text + "\u{2069}" }

    // MARK: Times

    /// 45s, 12m, 3h, 6d, then the day. Every language has its own short units. A time ahead counts as now.
    static func relative(_ date: Date, now: Date = Date(), in language: AppLocale = .current, timeZone: TimeZone = .current) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        let unit: Duration.UnitsFormatStyle.Unit
        switch seconds {
        case ..<60: unit = .seconds
        case ..<3600: unit = .minutes
        case ..<86_400: unit = .hours
        case ..<604_800: unit = .days
        default: return day(date, in: language, timeZone: timeZone)
        }
        // 3h and 3 س, but 3 Std. and 3 時間: in many languages the narrowest unit is plain English.
        let width: Duration.UnitsFormatStyle.UnitWidth = [.en, .ar].contains(language) ? .narrow : .abbreviated
        let text = Duration.seconds(seconds).formatted(
            .units(allowed: [unit], width: width, fractionalPart: .hide(rounded: .down)).locale(language.format()))
        // Arabic letters would lean against the digit.
        guard language == .ar, let letter = text.firstIndex(where: \.isLetter), !text[..<letter].hasSuffix(" ") else { return text }
        return text[..<letter] + " " + text[letter...]
    }

    /// Dec 24.
    static func day(_ date: Date, in language: AppLocale = .current, timeZone: TimeZone = .current) -> String {
        formatter("MMMd", language, timeZone).string(from: date)
    }

    /// Thu, Dec 24.
    static func weekday(_ date: Date, in language: AppLocale = .current, timeZone: TimeZone = .current) -> String {
        formatter("EEEMMMd", language, timeZone).string(from: date)
    }

    /// Dec 24, 2026.
    static func date(_ date: Date, in language: AppLocale = .current, timeZone: TimeZone = .current) -> String {
        formatter("yMMMd", language, timeZone).string(from: date)
    }

    /// 9:08 PM, or 21:08 when the device shows 24 hours.
    static func time(_ date: Date, in language: AppLocale = .current, timeZone: TimeZone = .current, is24Hour: Bool = deviceShows24Hours) -> String {
        formatter("jmm", language, timeZone, is24Hour: is24Hour).string(from: date)
    }

    /// Dec 24, 2026 at 9:08 PM.
    static func dateTime(_ date: Date, in language: AppLocale = .current, timeZone: TimeZone = .current, is24Hour: Bool = deviceShows24Hours) -> String {
        formatter(nil, language, timeZone, is24Hour: is24Hour).string(from: date)
    }

    /// A locale made from a name does not know this setting of the device.
    static var deviceShows24Hours: Bool {
        [.zeroToTwentyThree, .oneToTwentyFour].contains(Locale.current.hourCycle)
    }

    #if !canImport(FoundationNetworking)
    /// "3 hours ago", for VoiceOver.
    static func spoken(_ date: Date, now: Date = Date(), in language: AppLocale = .current) -> String {
        let format = RelativeDateTimeFormatter()
        format.locale = language.format()
        return format.localizedString(for: min(date, now), relativeTo: now)
    }
    #endif

    /// Making a formatter is slow, using one is fast and safe from any thread.
    private static func formatter(_ template: String?, _ language: AppLocale, _ timeZone: TimeZone, is24Hour: Bool = false) -> DateFormatter {
        let key = "\(template ?? "-")|\(language.rawValue)|\(is24Hour)|\(timeZone.identifier)"
        return cache.value(for: key) {
            let format = DateFormatter()
            format.locale = language.format(is24Hour: is24Hour)
            format.timeZone = timeZone
            if let template {
                format.setLocalizedDateFormatFromTemplate(template)
            } else {
                format.dateStyle = .medium
                format.timeStyle = .short
            }
            return format
        }
    }

    private static let cache = FormatterCache()

    private final class FormatterCache: @unchecked Sendable {
        private let lock = NSLock()
        private var formatters: [String: DateFormatter] = [:]

        func value(for key: String, make: () -> DateFormatter) -> DateFormatter {
            lock.withLock {
                if let known = formatters[key] { return known }
                let new = make()
                formatters[key] = new
                return new
            }
        }
    }
}
