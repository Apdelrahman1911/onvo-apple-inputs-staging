import SwiftUI

/// The sentences of a row.
@MainActor
extension AppNotification {
    var names: String {
        switch who {
        case .guest: tr("guest.name")
        case .someone: tr("alerts.who.someone")
        case .one(let name): tr("alerts.who.one", ["a": name])
        case .two(let first, let second): tr("notif.aggTwo", ["a": first, "b": second])
        case .several(let first, let second): tr("alerts.who.several", ["a": first, "b": second])
        case .many(let first, let others): tr("alerts.who.others", count: others, ["a": first])
        }
    }

    /// - Parameter seals: what stands after the name, when it is one person.
    func sentence(at textSize: DynamicTypeSize, seals: Text? = nil) -> Text {
        // Every language puts the names where they belong. The mark holds their place until they are drawn bold.
        let mark = "\u{FFFC}"
        let parts = tr(sentenceKey, count: people, ["names": mark]).components(separatedBy: mark)
        let words = { (text: String) in Text(verbatim: text).onvoFace(.callout, weight: .regular, at: textSize) }
        // The marks keep a name of the other script from turning the sentence around.
        let bold = Text(verbatim: "\u{2068}\(names)\u{2069}").onvoFace(.callout, weight: .semibold, at: textSize)
        let who = seals.map { bold + Text(verbatim: "\u{00A0}") + $0 } ?? bold
        return words(parts[0]) + who + words(parts.dropFirst().joined())
    }

    var quote: String? {
        guard let preview, !preview.isEmpty else { return nil }
        return "“\(preview)”"
    }

    var time: String {
        date.map { OnvoFormat.relative($0) } ?? ""
    }

    /// Everything a row says, for VoiceOver.
    var spoken: String {
        let ago = date.map { OnvoFormat.spoken($0) }
        let words = destination == nil ? [tr("notif.unavailable")] : [tr(sentenceKey, count: people, ["names": names]), preview]
        return (words + [ago]).compactMap { $0 }.joined(separator: ", ")
    }
}

extension AppNotification {
    var icon: OnvoIcon {
        switch kind {
        case .question: .help
        case .reply, .answer: .reply
        case .like, .storyLike: .heart
        case .follow: .personPlus
        case .repost: .repost
        case .storyView: .eye
        case .storyComment: .comment
        case .gameComment: .games
        case .roomReady: .people
        case .plusGift: .gift
        case .crewInvite, .crewJoined: .people
        }
    }
}
