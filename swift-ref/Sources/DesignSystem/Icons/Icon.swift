import SwiftUI
import UIKit

/// Draws an icon of the set in the current foreground style.
///
///     Icon(.heart, filled: game.liked, size: 22)
///
/// It grows with Dynamic Type, turns around in Arabic where it points along the
/// reading direction, and is silent for VoiceOver unless it gets a label.
struct Icon: View {
    private let icon: OnvoIcon
    private let filled: Bool
    private let label: String?
    @ScaledMetric private var size: CGFloat

    init(_ icon: OnvoIcon, filled: Bool = false, size: CGFloat = OnvoIcon.standardSize,
         relativeTo style: Font.TextStyle = .body, label: String? = nil) {
        self.icon = icon
        self.filled = filled
        self.label = label
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    var body: some View {
        Image(onvo: icon, filled: filled)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .flipsForRightToLeftLayoutDirection(OnvoIcon.directional.contains(icon))
            .accessibilityHidden(label == nil)
            .accessibilityLabel(Text(verbatim: label ?? ""))
    }
}

extension OnvoIcon {
    /// Side of the canvas the icons are drawn on, in points.
    static let standardSize: CGFloat = 24

    /// Name in the asset catalog. Icons without a solid version keep their outline.
    func assetName(filled: Bool) -> String {
        filled && Self.solid.contains(self) ? "icon.\(rawValue).solid" : "icon.\(rawValue)"
    }

    /// For places that take UIKit images, such as tab bars and system menus.
    func uiImage(filled: Bool = false) -> UIImage? {
        let image = UIImage(named: assetName(filled: filled))?.withRenderingMode(.alwaysTemplate)
        return Self.directional.contains(self) ? image?.imageFlippedForRightToLeftLayoutDirection() : image
    }
}

extension Image {
    /// The plain image at its natural 24 points, for tab items and menus. Use `Icon` in layouts.
    init(onvo icon: OnvoIcon, filled: Bool = false) {
        self = Image(icon.assetName(filled: filled)).renderingMode(.template)
    }
}

extension Label where Title == Text, Icon == Image {
    /// A label for menus, tabs and toolbars.
    init(_ title: String, onvo icon: OnvoIcon, filled: Bool = false) {
        self.init { Text(verbatim: title) } icon: { Image(onvo: icon, filled: filled) }
    }
}

/// A menu item that takes something away. The system writes the words of such an item in red, but gives its icon the tint of
/// the app. Only with the system's own red as the tint do both get the very same colour, also over colours behind the glass.
struct DangerButton: View {
    private let title: String
    private let icon: OnvoIcon
    private let action: () -> Void

    init(_ title: String, onvo icon: OnvoIcon, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(role: .destructive, action: action) { Label(title, onvo: icon) }.tint(.red)
    }
}
