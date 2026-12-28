import SwiftUI

/// A round face. Without a photo it shows the first letter of the name. People without a name
/// have a `GuestAvatar`. The picture of a business is a square with round corners: its address ends with `#business`,
/// so it has the right shape also where nothing else is known about the account.
///
///     Avatar(url: author.avatarUrl, name: author.name)
///     Avatar(url: person.avatarUrl, name: person.name, size: 66, ring: person.hasSeenAll ? .seen : .unseen)
///
/// `size` is the size of the whole view. A ring takes its space from the face, so people
/// with and without a story line up. VoiceOver skips the face: the name stands next to it.
/// A button that shows nothing but a face needs its own label, and a row has to say in words
/// what the ring and the live dot mean.
struct Avatar: View {
    let url: String?
    let name: String
    var size: CGFloat = 40
    /// Shown when `url` does not load.
    var fallbackURL: String? = nil
    var ring: StoryRing.State? = nil
    /// The person is in a game or room right now.
    var isLive: Bool = false

    private var shape: AvatarShape { AvatarShape(url) }
    private var faceSize: CGFloat { ring == nil ? size : size - 2 * StoryRing.inset(for: size) }

    var body: some View {
        AvatarPicture(face: AvatarFace(address: url, fallback: fallbackURL, name: name), name: name, size: faceSize)
            .frame(width: faceSize, height: faceSize)
            .clipShape(shape)
            .overlay(shape.strokeBorder(OnvoColor.artEdge, lineWidth: 0.5))
            .frame(width: size, height: size)
            .overlay { if let ring { StoryRing(ring, size: size, shape: shape) } }
            .overlay(alignment: .bottomTrailing) {
                if ring == .own {
                    AddStoryMark(size: max(16, size * 0.34))
                } else if isLive {
                    LiveMark(size: max(8, size * 0.24))
                }
            }
            .contentShape(shape)
            .accessibilityHidden(true)
    }
}

/// A circle for people, and a square with round corners for a business.
struct AvatarShape: InsettableShape {
    let isSquare: Bool
    private var inset: CGFloat = 0

    init(isSquare: Bool = false) { self.isSquare = isSquare }
    init(_ address: String?) { isSquare = address?.hasSuffix("#business") == true }

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        return isSquare ? RoundedRectangle(cornerRadius: rect.width * 0.26, style: .continuous).path(in: rect) : Circle().path(in: rect)
    }

    func inset(by amount: CGFloat) -> AvatarShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}

/// The face of somebody without a name. The server chooses the picture, so it is the same one on
/// every device; the app never draws one of its own.
struct GuestAvatar: View {
    /// Whom the server sent for this person. Only its stand-in for a guest is ever shown: a real
    /// face that came along must not give anybody away.
    var author: Author?
    var size: CGFloat = 40
    @Environment(\.guestAvatarUrl) private var general

    var body: some View {
        AvatarPicture(face: .guest(Self.address(author, general: general)), name: "", size: size)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(OnvoColor.artEdge, lineWidth: 0.5))
            .contentShape(Circle())
            .accessibilityHidden(true)
    }

    static func address(_ author: Author?, general: String?) -> String? {
        if let author, author.isGuest, let own = author.avatarUrl, !own.isEmpty { return own }
        return general
    }
}

private struct GuestAvatarKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// `guestAvatarUrl` of the status response, for guests who come without a picture.
    var guestAvatarUrl: String? {
        get { self[GuestAvatarKey.self] }
        set { self[GuestAvatarKey.self] = newValue }
    }
}

private struct AvatarPicture: View {
    let face: AvatarFace
    let name: String
    let size: CGFloat

    var body: some View {
        switch face {
        case .picture(let url, let fallback):
            RemoteImage(url: url, targetSize: CGSize(width: size, height: size)) { absence in
                if absence == .loading {
                    NeutralPlaceholder()
                } else if let fallback {
                    RemoteImage(url: fallback, targetSize: CGSize(width: size, height: size)) { absence in
                        if absence == .loading { NeutralPlaceholder() } else { placeholder }
                    }
                } else {
                    placeholder
                }
            }
        case .initial, .person:
            placeholder
        }
    }

    private var placeholder: some View {
        Group {
            if case .initial(let letter) = AvatarFace.placeholder(for: name) {
                Text(verbatim: letter).onvoInitialFont(letter, size: size * 0.42)
            } else {
                FixedIcon(.person, size: size * 0.52)
            }
        }
        .foregroundStyle(OnvoColor.text)
        .frame(width: size, height: size)
        .background(OnvoColor.accentSoft)
        // The soft tone is see-through in the dark; faces in a stack must cover each other.
        .background(OnvoColor.canvas)
    }
}

/// The plus on the own story ring.
struct AddStoryMark: View {
    let size: CGFloat

    var body: some View {
        FixedIcon(.plus, size: size * 0.7)
            .foregroundStyle(OnvoColor.onAction)
            .frame(width: size, height: size)
            .background(OnvoColor.action, in: Circle())
            .background(OnvoColor.canvas, in: Circle().inset(by: -2))
    }
}

private struct LiveMark: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(OnvoColor.ring)
            .frame(width: size, height: size)
            .background(OnvoColor.canvas, in: Circle().inset(by: -2))
    }
}

/// `Icon` grows with the text size. A face does not, so neither may the icon in it.
private struct FixedIcon: View {
    let icon: OnvoIcon
    let size: CGFloat

    init(_ icon: OnvoIcon, size: CGFloat) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        Image(onvo: icon, filled: true)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}
