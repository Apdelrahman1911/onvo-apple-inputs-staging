import SwiftUI
import UIKit

/// Copies an address and says so on the button for a moment.
struct CopyLinkButton: View {
    let url: URL
    let title: String
    let done: String
    var kind = OnvoButtonStyle.Kind.primary
    var size = OnvoButtonStyle.Size.regular
    var fullWidth = false
    @State private var copies = 0
    @State private var isCopied = false

    var body: some View {
        OnvoButton(isCopied ? done : title, icon: isCopied ? .check : .copy, kind: kind, size: size, fullWidth: fullWidth) {
            UIPasteboard.general.string = url.absoluteString
            copies += 1
            isCopied = true
            UIAccessibility.post(notification: .announcement, argument: done)
        }
        .contentTransition(.opacity)
        .onvoAnimation(OnvoMotion.control, value: isCopied)
        .sensoryFeedback(.success, trigger: copies)
        .task(id: copies) {
            guard isCopied else { return }
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { isCopied = false }
        }
    }
}

/// The address itself, with the button that copies it.
struct AddressField: View {
    let url: URL
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isLarge = textSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.md))
            : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        layout {
            Text(verbatim: OnvoFormat.leftToRight(MemberAddress.text(url)))
                .onvoFont(.callout)
                .foregroundStyle(OnvoColor.text)
                .lineLimit(isLarge ? 3 : 1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            CopyLinkButton(url: url, title: tr("share.copyLink"), done: tr("share.copied"), size: .small, fullWidth: isLarge)
                .fixedSize(horizontal: !isLarge, vertical: true)
        }
        .padding(.leading, OnvoSpacing.lg)
        .padding(.trailing, isLarge ? OnvoSpacing.lg : OnvoSpacing.sm)
        .padding(.vertical, isLarge ? OnvoSpacing.md : OnvoSpacing.sm)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
    }
}
