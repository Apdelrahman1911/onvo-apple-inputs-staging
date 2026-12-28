import Foundation

/// The looks of a shared picture, in the order in which they are offered.
///
/// All of them are drawn, from the art of the piece, its colors and the lime of ONVO. A look that needs something the
/// piece does not have, such as a code for an address, is left out for it.
enum ShareDesign: String, CaseIterable, Identifiable, Sendable {
    /// The art fills the picture and the words stand on it.
    case cinema
    /// The warm light around a person.
    case aura
    /// A trading card with an edge of foil.
    case holo
    /// A message that has just arrived on a locked phone.
    case lock
    /// The front page of a magazine.
    case magazine
    /// The card of the app on the melted colors of the art.
    case glass
    /// An old screen with lines, hearts and colors that do not meet.
    case arcade
    /// The bill for a good time.
    case receipt
    /// A cartridge with the art as its label.
    case cartridge
    /// A ticket with the code of the address.
    case pass
    /// Tubes of light on a wall of bricks.
    case neon
    /// The question and the answer as a chat.
    case chat
    /// Dots, thick lines and a speech bubble.
    case comic
    /// The face or the cover as a sticker, with the words as a speech bubble.
    case sticker
    /// The art in black and lime, with very large words.
    case duotone
    /// Windows of an old desktop.
    case popup
    /// Words in lamps, as above a stadium.
    case board
    case night, paper
    /// The art as the cover of a record.
    case album
    /// A photo print with the words on its white edge.
    case print
    case lemon

    var id: Self { self }

    /// Everybody can share these. The others belong to Plus.
    static let free: Set<ShareDesign> = [.cinema, .aura, .lock, .glass, .receipt, .pass, .chat, .sticker, .night, .paper]

    var isPremium: Bool { !Self.free.contains(self) }

    /// The looks for one piece, the one that suits it best first.
    static func all(for kind: ShareItem.Kind, hasArt: Bool) -> [ShareDesign] {
        let first: [ShareDesign] = switch kind {
        case .post: hasArt ? [.cinema, .glass] : [.glass, .night]
        case .question: [.chat, .glass]
        case .profile: [.pass, .cinema]
        case .messageLink: [.sticker, .glass]
        case .game, .invite: [.cinema, .pass]
        case .room: [.pass, .cinema]
        case .story: []
        }
        guard kind != .story else { return [] }
        let words: Set<ShareItem.Kind> = [.post, .question]
        return first + allCases.filter { design in
            guard !first.contains(design) else { return false }
            return switch design {
            case .pass: !words.contains(kind)
            case .chat: words.contains(kind)
            case .cinema, .album, .print, .magazine: hasArt || !words.contains(kind)
            default: true
            }
        }
    }

    /// A different look for every place on the share sheet, only from those this person may use.
    static func offers(for kind: ShareItem.Kind, hasArt: Bool, hasPlus: Bool) -> [PictureSpot: ShareDesign] {
        let designs = all(for: kind, hasArt: hasArt).filter { hasPlus || !$0.isPremium }
        guard !designs.isEmpty else { return [:] }
        var offers: [PictureSpot: ShareDesign] = [:]
        // Snapchat is where stickers come from.
        if designs.contains(.sticker) { offers[.snapchat] = .sticker }
        var rest = designs.filter { $0 != offers[.snapchat] }
        if rest.isEmpty { rest = designs }
        for (index, spot) in PictureSpot.allCases.filter({ offers[$0] == nil }).enumerated() {
            offers[spot] = rest[index % rest.count]
        }
        return offers
    }
}
