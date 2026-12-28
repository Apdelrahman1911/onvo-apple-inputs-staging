import ImageIO
import Intents
import UIKit
import UniformTypeIdentifiers
import UserNotifications

/// Makes a push look like what it is: a message from somebody. Their face stands where the icon of the app would be, with the
/// icon small at its corner, and the words are in the language of the app. The extension does it before the phone shows it.
///
/// What it needs lies under `onvo` in the push, see `push-alert.ts` on the server.
struct PushAlert: Sendable {
    /// Loads a picture. Nil when it takes too long, because a message without a face is better than none.
    var load: @Sendable (URL) async -> Data? = PushAlert.fetch
    var language = SharedStore.language

    static let message = "message"
    /// Points, for the largest place a face has in a notification.
    private static let face = 192
    private static let image = 900

    func dress(_ original: UNNotificationContent) async -> UNNotificationContent {
        guard let extra = original.userInfo["onvo"] as? [String: Any],
              let content = original.mutableCopy() as? UNMutableNotificationContent else { return original }
        translate(content, extra["say"] as? [String: Any] ?? [:])
        async let face = picture(extra["avatar"], side: Self.face)
        async let image = picture(extra["image"], side: Self.image)
        let attachments = (await image).flatMap(Self.attachment).map { [$0] } ?? []
        let group = extra["group"] as? String
        // Next to a face the phone leaves out the second line, unless it is the name of a group.
        if group == nil, !content.subtitle.isEmpty {
            content.body = content.subtitle + "\n" + content.body
            content.subtitle = ""
        }
        let dressed = Self.from(content.title, face: await face, group: group, content)?.mutableCopy() as? UNMutableNotificationContent ?? content
        // Last, because taking over the person drops them.
        dressed.attachments = attachments
        return dressed
    }

    // MARK: Words

    /// The server writes English. Whatever is a sentence of ours, and not the words of a person, the app knows in its own language.
    private func translate(_ content: UNMutableNotificationContent, _ say: [String: Any]) {
        guard !say.isEmpty, language != .en else { return }
        let words = StringTable(directory: Bundle.onvo.url(forResource: "Localization", withExtension: nil), languages: [language.rawValue])
        func text(_ place: String) -> String? {
            guard let line = say[place] as? [String: String], let key = line["key"].map({ "push." + $0 }) else { return nil }
            let text = words.text(key, language: language.rawValue)
            // A newer server can have a sentence that this version of the app does not know.
            return text == key ? nil : StringTable.fill(text, ["title": line["title"] ?? ""], language: language.rawValue)
        }
        if let title = text("title") { content.title = title }
        if let subtitle = text("subtitle") { content.subtitle = subtitle }
        if let body = text("body") { content.body = body }
    }

    // MARK: Person

    private static func from(_ name: String, face: Data?, group: String?, _ content: UNMutableNotificationContent) -> UNNotificationContent? {
        let id = content.userInfo["actor_id"] as? String ?? "guest"
        let picture = face.map(INImage.init(imageData:))
        let person = INPerson(personHandle: INPersonHandle(value: id, type: .unknown), nameComponents: nil, displayName: name,
                              image: picture, contactIdentifier: nil, customIdentifier: id)
        let intent = INSendMessageIntent(recipients: nil, outgoingMessageType: .outgoingMessageText, content: content.body,
                                         speakableGroupName: group.map(INSpeakableString.init(spokenPhrase:)),
                                         conversationIdentifier: content.threadIdentifier, serviceName: nil, sender: person, attachments: nil)
        // A group shows who wrote, like the list of chats does.
        if group != nil, let picture { intent.setImage(picture, forParameterNamed: \.speakableGroupName) }
        // Only a chat is something the phone may suggest later, such as in Focus or when sharing.
        if content.categoryIdentifier == message {
            let interaction = INInteraction(intent: intent, response: nil)
            interaction.direction = .incoming
            interaction.groupIdentifier = content.threadIdentifier
            interaction.donate(completion: nil)
        }
        return try? content.updating(from: intent)
    }

    // MARK: Pictures

    private func picture(_ address: Any?, side: Int) async -> Data? {
        guard let url = (address as? String).flatMap(URL.init), let data = await load(url) else { return nil }
        return Self.small(data, side: side)
    }

    static func fetch(_ url: URL) async -> Data? {
        let settings = URLSessionConfiguration.ephemeral
        settings.timeoutIntervalForRequest = 8
        settings.timeoutIntervalForResource = 12
        guard let (data, answer) = try? await URLSession(configuration: settings).data(from: url),
              (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// Never more in memory than the size it is shown in. An extension has little of it.
    static func small(_ data: Data, side: Int) -> Data? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: side]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.88)
    }

    private static func attachment(_ image: Data) -> UNNotificationAttachment? {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        guard (try? image.write(to: file)) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: "image", url: file, options: [UNNotificationAttachmentOptionsTypeHintKey: UTType.jpeg.identifier])
    }
}
