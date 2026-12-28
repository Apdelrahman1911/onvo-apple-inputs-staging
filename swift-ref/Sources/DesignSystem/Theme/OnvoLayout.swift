import CoreText
import SwiftUI

/// Corner radii. A shape inside another uses the outer radius minus the padding.
enum OnvoRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 11
    /// Thumbnails in rows.
    static let lg: CGFloat = 14
    /// Covers in a grid.
    static let xl: CGFloat = 18
    /// Large covers and media.
    static let xxl: CGFloat = 22
    /// Cards and grouped sections.
    static let card: CGFloat = 24
    static let bubble: CGFloat = 20
    /// The corner of a bubble next to its sender.
    static let bubbleTail: CGFloat = 6
    static let pill: CGFloat = 999
}

enum OnvoSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    /// Between the sections of a page.
    static let section: CGFloat = 28
    /// Between sections with a title of their own, such as the shelves of the Store. Space alone keeps them
    /// apart, so it is clearly more than between a title and what belongs to it.
    static let shelf: CGFloat = 44
    /// The side margin of a page. The same as the system's, which is wider on large phones: titles and
    /// buttons of its bars stand on one line with what is below them.
    static let page: CGFloat = OnvoSize.isLargeScreen ? 20 : 16
    /// Between two cards next to or below each other.
    static let feed: CGFloat = 8
}

enum OnvoSize {
    /// A Plus, Pro Max or iPad. Read once, on the first screen that asks.
    static let isLargeScreen: Bool = {
        let size = MainActor.assumeIsolatedOrWait { UIScreen.main.bounds.size }
        return min(size.width, size.height) >= 414
    }()
    /// The smallest comfortable touch target.
    static let touch: CGFloat = 44
    /// Text columns stop growing here on iPad and in landscape.
    static let readable: CGFloat = 640
    /// Grids and store pages stop growing here.
    static let wide: CGFloat = 1080
}

private extension MainActor {
    /// Text is measured on other threads too, and the size of the screen is only known on the main one.
    static func assumeIsolatedOrWait<Value: Sendable>(_ read: @MainActor () -> Value) -> Value {
        if Foundation.Thread.isMainThread { return MainActor.assumeIsolated(read) }
        return DispatchQueue.main.sync { MainActor.assumeIsolated(read) }
    }
}

extension RoundedRectangle {
    /// ONVO shapes always use continuous corners.
    static func onvo(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}

extension View {
    func onvoCorners(_ radius: CGFloat) -> some View {
        clipShape(RoundedRectangle.onvo(radius))
    }

    /// The faint inner edge that separates art from a background of the same tone.
    func artEdge(_ radius: CGFloat) -> some View {
        overlay(RoundedRectangle.onvo(radius).strokeBorder(OnvoColor.artEdge, lineWidth: 0.5).allowsHitTesting(false))
    }

    /// Centers a text column on wide screens and keeps the page margin on phones.
    func readableWidth(_ width: CGFloat = OnvoSize.readable) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }
}

extension OnvoColor {
    static let artEdge = Color(light: Tone(0x000000, 0.06), dark: Tone(0xFFFFFF, 0.09))
}
