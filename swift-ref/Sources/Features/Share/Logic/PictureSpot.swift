import Foundation

/// The shape of a picture. All are 360 wide while they are drawn, and three times that when they leave.
enum ShareCanvas: CaseIterable, Hashable, Sendable {
    /// 9:16, a whole screen.
    case story
    /// 4:5, the tallest that a feed shows whole.
    case portrait
    /// 1:1, which a post on X never cuts.
    case square

    var size: CGSize {
        switch self {
        case .story: CGSize(width: 360, height: 640)
        case .portrait: CGSize(width: 360, height: 450)
        case .square: CGSize(width: 360, height: 360)
        }
    }

    var ratio: CGFloat { size.width / size.height }

    /// Stories draw their own buttons over the top and the bottom.
    var margins: (top: CGFloat, bottom: CGFloat) {
        switch self {
        case .story: (78, 92)
        case .portrait: (28, 28)
        case .square: (24, 24)
        }
    }
}

/// A place in another app that takes a picture. Each has its own shape and its own last steps,
/// because only some of them take the link along.
enum PictureSpot: String, CaseIterable, Identifiable, Sendable {
    case instagramStory, snapchat, x, whatsAppStatus, instagramPost

    var id: Self { self }

    var app: String {
        switch self {
        case .instagramStory, .instagramPost: "Instagram"
        case .snapchat: "Snapchat"
        case .x: "X"
        case .whatsAppStatus: "WhatsApp"
        }
    }

    var canvas: ShareCanvas {
        switch self {
        case .instagramStory, .snapchat, .whatsAppStatus: .story
        case .instagramPost: .portrait
        case .x: .square
        }
    }

    /// How the picture gets there.
    enum Way: Equatable, Sendable {
        /// The app opens with the picture in its editor.
        case direct
        /// The app opens with the words and the link, and the picture waits to be pasted.
        case paste
        /// The person picks the app in the system's sheet.
        case sheet
    }

    /// Snapchat only opens its editor for apps that it knows by an ID.
    func way(snapID: String?) -> Way {
        switch self {
        case .instagramStory: .direct
        case .snapchat: snapID == nil ? .sheet : .direct
        case .x: .paste
        case .whatsAppStatus, .instagramPost: .sheet
        }
    }

    /// What is left to do in the other app, as keys of texts. The link is on the clipboard by then,
    /// except on X, where the clipboard holds the picture and the link is in the post.
    func steps(_ way: Way, hasLink: Bool) -> [String] {
        let id = "share.step.\(rawValue)"
        switch self {
        case .x: return ["share.step.copiedPicture", id]
        case .instagramPost: return ["\(id).pick", hasLink ? id : nil].compactMap { $0 }
        case .instagramStory, .snapchat, .whatsAppStatus:
            return [hasLink ? "share.step.copiedLink" : nil, way == .sheet ? "\(id).pick" : nil, hasLink ? id : nil].compactMap { $0 }
        }
    }
}
