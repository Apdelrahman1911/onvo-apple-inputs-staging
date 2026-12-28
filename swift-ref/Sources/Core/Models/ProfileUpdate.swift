import Foundation

/// `POST settings/profile`. A field that stays nil is left out and keeps its value.
struct ProfileUpdate: Encodable, Sendable, Equatable {
    static let maxInterests = 12

    var displayName: String?
    var givenName: String?
    var bio: String?
    /// The file id of a finished upload of the kind `avatar`.
    var avatarUploadId: String?
    /// True takes the photo away.
    var clearAvatar: Bool?
    var preferredCategories: [String]?
    var skin: ProfileSkin?
    var header: ProfileHeader?
    /// The file id of a finished upload of the kind `header`.
    var headerUploadId: String?
    var smallAvatar: Bool?
    var showCountry: Bool?
    var showRoom: Bool?
    var country: String?
    var gender: String?
    var birthDate: String?
    var showGender: Bool?

    var isEmpty: Bool { self == ProfileUpdate() }

    // Request bodies are not converted, so the wire names are spelled out.
    private enum CodingKeys: String, CodingKey {
        case displayName = "display_name", givenName = "given_name", bio, country
        case gender, birthDate = "birth_date", showGender = "show_gender"
        case avatarUploadId = "avatar_upload_id", clearAvatar = "clear_avatar"
        case preferredCategories = "preferred_categories", skin = "profile_skin"
        case header = "profile_header", headerUploadId = "header_upload_id"
        case smallAvatar = "small_avatar", showCountry = "show_country", showRoom = "show_room"
    }
}

/// Only the authenticated settings form may read or write a birth date.
/// A calendar day is stored in UTC so it never shifts across time zones.
struct PersonalDetails {
    enum Invalid: Error { case incomplete }
    var gender: String?
    var country: String?
    var birthDate: Date?
    var showGender: Bool
    var showCountry: Bool
    let dates: ClosedRange<Date>

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private static var format: Date.ISO8601FormatStyle {
        .iso8601.year().month().day()
    }

    init(_ user: SettingsInfo.User, now: Date = Date()) {
        let calendar = Self.calendar
        let first = calendar.date(from: DateComponents(year: 1900, month: 1, day: 1))!
        let last = calendar.date(byAdding: .year, value: -13, to: calendar.startOfDay(for: now))!
        dates = first...last
        gender = user.gender
        country = user.country?.uppercased()
        showGender = user.showGender
        showCountry = user.showCountry
        if let day = user.birthDate, let parsed = try? Self.format.parse(day),
           parsed.formatted(Self.format) == day, dates.contains(parsed) {
            birthDate = parsed
        }
    }

    var update: ProfileUpdate? {
        guard let gender, gender == "male" || gender == "female",
              let country, OnvoCountry.byCode[country] != nil,
              let birthDate, dates.contains(birthDate) else { return nil }
        return ProfileUpdate(showCountry: showCountry, country: country, gender: gender,
                             birthDate: birthDate.formatted(Self.format), showGender: showGender)
    }
}
