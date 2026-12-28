import Foundation
import OnvoPlay

/// Where the game and its controls sit on the screen. The numbers are the browser player's:
/// games place their own buttons right below the bar and in the bottom corners.
///
/// All frames are physical, with the origin at the top left. The game is never mirrored.
struct PlayerGeometry: Equatable {
    struct Insets: Equatable {
        var top: CGFloat = 0
        var left: CGFloat = 0
        var bottom: CGFloat = 0
        var right: CGFloat = 0
        /// The buttons of a window on iPad: in the top left corner, or the right one in Arabic.
        var leftButtons = CGSize.zero
        var rightButtons = CGSize.zero
    }

    static let barHeight: CGFloat = 46
    /// Space a full-screen game keeps free under the bar.
    private static let barClearance: CGFloat = 8

    let size: CGSize
    let safeArea: Insets
    let layout: PlayGame.Layout

    /// Distance of the controls to the edges.
    var gutter: CGFloat {
        if size.width <= 365 { return 6 }
        return size.width <= 680 || size.height <= 520 ? 10 : 16
    }

    /// The sheet stands beside the game instead of in front of it.
    var usesSidePanel: Bool { size.width >= 700 || size.height < 510 }

    /// The two groups of controls live inside this strip.
    var bar: CGRect {
        let top = max(gutter, safeArea.top)
        func beside(_ buttons: CGSize) -> CGFloat { buttons.height > top ? buttons.width + gutter : 0 }
        let left = max(gutter, safeArea.left, beside(safeArea.leftButtons))
        let right = max(gutter, safeArea.right, beside(safeArea.rightButtons))
        return CGRect(x: left, y: top, width: max(0, size.width - left - right), height: Self.barHeight)
    }

    /// First line under the bar: messages, and the game itself in layouts with a bar of their own.
    var rail: CGFloat { bar.maxY + gutter }

    private var isFullBleed: Bool { layout == .immersive || layout == .minimal }

    var game: CGRect {
        switch layout {
        case .immersive, .minimal:
            return CGRect(origin: .zero, size: size)
        case .standard:
            return CGRect(x: 0, y: rail, width: size.width, height: max(0, size.height - rail))
        case .portrait:
            let height = max(0, size.height - rail)
            let width = min(size.width, max(320, size.height * 0.64))
            return CGRect(x: (size.width - width) / 2, y: rail, width: width, height: height)
        }
    }

    /// What the game is told. The top inset stays the same while the controls are tucked
    /// away, so the game's own interface does not jump.
    func viewport(collapsed: Bool) -> GameViewport {
        let frame = game
        let covered = max(safeArea.top, bar.maxY + (isFullBleed ? Self.barClearance : 0))
        return GameViewport(
            width: Double(frame.width), height: Double(frame.height),
            insets: .init(top: Self.inset(covered - frame.minY),
                          right: Self.inset(frame.maxX - (size.width - safeArea.right)),
                          bottom: Self.inset(frame.maxY - (size.height - safeArea.bottom)),
                          left: Self.inset(safeArea.left - frame.minX)),
            layout: layout, fullscreen: true, collapsed: collapsed)
    }

    private static func inset(_ value: CGFloat) -> Double { Double(max(0, value.rounded(.up))) }

    // MARK: Small state

    static let smallControl: CGFloat = 44

    /// Center of the one round button in a corner.
    func center(of corner: PlayerCorner) -> CGPoint {
        let half = Self.smallControl / 2
        let bottom = size.height - max(gutter, safeArea.bottom) - half
        return CGPoint(x: corner.isLeft ? bar.minX + half : bar.maxX - half,
                       y: corner.isTop ? bar.midY : bottom)
    }

    /// The corner a dragged button flies to. `point` is where the throw would end.
    func corner(near point: CGPoint) -> PlayerCorner {
        switch (point.x < size.width / 2, point.y < size.height / 2) {
        case (true, true): .topLeft
        case (false, true): .topRight
        case (true, false): .bottomLeft
        case (false, false): .bottomRight
        }
    }
}

/// Corners are physical: the button stays where the finger left it, in every language.
enum PlayerCorner: String, CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    var isLeft: Bool { self == .topLeft || self == .bottomLeft }
    var isTop: Bool { self == .topLeft || self == .topRight }
    /// For the VoiceOver action that replaces dragging.
    var opposite: PlayerCorner {
        switch self {
        case .topLeft: .topRight
        case .topRight: .topLeft
        case .bottomLeft: .bottomRight
        case .bottomRight: .bottomLeft
        }
    }
}

/// The picture of the player shrinking into a cover or the bar and growing back.
struct PlayerMorph: Equatable {
    /// 0 is full screen, 1 sits on the target.
    var progress: CGFloat
    let screen: CGSize
    let target: CGRect
    /// Corner radius on the target, and of the device's screen while the player is dragged.
    var targetRadius: CGFloat = 14
    var screenRadius: CGFloat = 44

    /// The visible window of the player on the screen.
    var frame: CGRect {
        CGRect(x: target.minX * progress, y: target.minY * progress,
               width: screen.width + (target.width - screen.width) * progress,
               height: screen.height + (target.height - screen.height) * progress)
    }

    /// The content keeps its proportions and fills the window.
    var scale: CGFloat {
        guard screen.width > 0, screen.height > 0 else { return 1 }
        return max(frame.width / screen.width, frame.height / screen.height, 0.01)
    }

    var radius: CGFloat {
        // Rounds quickly at the start, so the player reads as a card as soon as it moves.
        let lifted = min(1, progress * 8)
        return progress == 0 ? 0 : screenRadius * lifted * (1 - progress) + targetRadius * progress
    }
}

/// When a drag on the top controls puts the player away.
enum DismissDrag {
    /// Pulling this far shrinks the player as much as a drag can.
    private static let reach: CGFloat = 520
    /// A drag never finishes the whole way by itself, so letting go still means something.
    private static let limit: CGFloat = 0.45

    static func progress(for translation: CGFloat, height: CGFloat) -> CGFloat {
        guard translation > 0 else { return 0 }
        let share = min(1, translation / min(reach, max(1, height)))
        return limit * (1 - pow(1 - share, 2))
    }

    static func minimizes(translation: CGFloat, predicted: CGFloat) -> Bool {
        translation > 24 && (translation > 140 || predicted > 320)
    }
}
