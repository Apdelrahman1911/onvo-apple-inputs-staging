import SwiftUI

/// The top of a sheet: title, optional line below it, and a close button.
///
///     SheetHeader(tr("rooms.create.title"))
///     SheetHeader(room.name, subtitle: game.title) { CoverImage(…) } trailing: { IconButton(…) }
struct SheetHeader<Leading: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let showsClose: Bool
    private let onClose: (() -> Void)?
    private let leading: Leading
    private let trailing: Trailing
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter onClose: replaces dismissing the sheet, for example to ask about unsaved text.
    init(_ title: String, subtitle: String? = nil, showsClose: Bool = true, onClose: (() -> Void)? = nil,
         @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.showsClose = showsClose
        self.onClose = onClose
        self.leading = leading()
        self.trailing = trailing()
    }

    private var lines: Int { typeSize.isAccessibilitySize ? 4 : 2 }

    var body: some View {
        HStack(alignment: .center, spacing: OnvoSpacing.md) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).onvoFont(.title2).foregroundStyle(OnvoColor.text).lineLimit(lines)
                if let subtitle {
                    Text(subtitle).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(lines)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            trailing
            if showsClose {
                IconButton(.close, label: tr("common.close"), surface: .fill, size: 34) {
                    if let onClose { onClose() } else { dismiss() }
                }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.lg)
        .padding(.bottom, OnvoSpacing.sm)
    }
}

extension SheetHeader where Leading == EmptyView, Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, showsClose: Bool = true, onClose: (() -> Void)? = nil) {
        self.init(title, subtitle: subtitle, showsClose: showsClose, onClose: onClose,
                  leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

extension SheetHeader where Leading == EmptyView {
    init(_ title: String, subtitle: String? = nil, showsClose: Bool = true, onClose: (() -> Void)? = nil,
         @ViewBuilder trailing: () -> Trailing) {
        self.init(title, subtitle: subtitle, showsClose: showsClose, onClose: onClose,
                  leading: { EmptyView() }, trailing: trailing)
    }
}
