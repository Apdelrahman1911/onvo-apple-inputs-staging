import SwiftUI

/// A face with the ring of its stories, and a mark when there is a game in them.
struct StoryRingFace: View {
    let user: Author
    let ring: StoryRing.State
    var game: GameRef?
    var size: CGFloat = 72
    /// From 0 to 1 while the own story is on its way. Nil when nothing is.
    var progress: Double?

    var body: some View {
        Avatar(url: user.avatarUrlLarge ?? user.avatarUrl, name: user.name, size: size, fallbackURL: user.avatarUrl,
               ring: progress == nil ? ring : .seen)
            .overlay {
                if let progress { StoryUploadRing(progress: progress, size: size, shape: AvatarShape(user.avatarUrl)).transition(.opacity) }
            }
            .overlay(alignment: .bottomTrailing) {
                if game != nil, progress == nil { GameMark(isSeen: ring == .seen, size: size * 0.32) }
            }
            .onvoAnimation(OnvoMotion.fade, value: progress == nil)
    }
}

/// How far the own story is.
private struct StoryUploadRing: View {
    let progress: Double
    let size: CGFloat
    let shape: AvatarShape

    var body: some View {
        shape
            .inset(by: 1.5)
            // Something is there from the start: the first bytes take the longest.
            .trim(from: 0, to: max(0.05, progress))
            .stroke(OnvoColor.ring, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .frame(width: size, height: size)
            .onvoAnimation(value: progress)
            .accessibilityHidden(true)
    }
}

private struct GameMark: View {
    let isSeen: Bool
    let size: CGFloat

    var body: some View {
        Image(onvo: .games, filled: true)
            .resizable()
            .scaledToFit()
            .frame(width: size * 0.62, height: size * 0.62)
            .foregroundStyle(isSeen ? .white : OnvoColor.ink)
            .frame(width: size, height: size)
            .background(isSeen ? Color(hex: 0x202020) : OnvoColor.lemon, in: Circle())
            .background(OnvoColor.canvas, in: Circle().inset(by: -3))
            .accessibilityHidden(true)
    }
}

/// What VoiceOver says about a ring, because colors and marks say nothing there.
@MainActor
enum StorySpeech {
    static func value(_ person: StoryPerson, isOwn: Bool) -> String {
        var parts = isOwn ? [] : [tr(person.isSeen ? "stories.row.a11y.seen" : "stories.row.a11y.unseen")]
        if let game = person.game {
            switch game.kind {
            case .game: parts.append(tr("stories.row.a11y.game"))
            case .invite: parts.append(tr("stories.row.a11y.invite"))
            case .room: parts.append(tr("stories.row.a11y.room"))
            }
        }
        return parts.formatted(.list(type: .and, width: .narrow).locale(Locale(identifier: L.shared.locale.rawValue)))
    }
}
