import SwiftUI

/// A row of round buttons that scrolls when they do not fit.
struct ShareTargetRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 0) { content() }
        }
        .contentMargins(.horizontal, OnvoSpacing.sm, for: .scrollContent)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }
}

/// An app or an action to share with.
struct ShareTargetButton: View {
    private let label: ShareTargetLabel
    private let action: () -> Void

    init(title: String, brand: LinkType, action: @escaping () -> Void) {
        label = ShareTargetLabel(title: title, brand: brand)
        self.action = action
    }

    init(title: String, icon: OnvoIcon, action: @escaping () -> Void) {
        label = ShareTargetLabel(title: title, icon: icon)
        self.action = action
    }

    /// ONVO itself, with its mark, next to the marks of the other apps.
    init(onvo title: String, action: @escaping () -> Void) {
        label = ShareTargetLabel(title: title)
        self.action = action
    }

    var body: some View {
        Button(action: action) { label }.buttonStyle(.pressable)
    }
}

/// The face of such a button, also for the system's own share link.
struct ShareTargetLabel: View {
    let title: String
    var brand: LinkType?
    var icon: OnvoIcon?

    var body: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if let brand {
                SocialMark(brand, size: 56, onDisc: true)
            } else if let icon {
                Icon(icon, size: 23)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.text)
                    .contentTransition(.opacity)
                    .frame(width: 56, height: 56)
                    .background(OnvoColor.fill, in: Circle())
            } else {
                Image("OnvoMark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 36)
                    .foregroundStyle(OnvoColor.onAction)
                    .frame(width: 56, height: 56)
                    .background(OnvoColor.action, in: Circle())
            }
            Text(verbatim: title)
                .onvoFont(.caption)
                .foregroundStyle(OnvoColor.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(width: 80)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityShowsLargeContentViewer { Text(verbatim: title) }
    }
}

/// The address, the same way as ever: copied, or handed to an app with a few words.
struct ShareLinkRow<OnOnvo: View>: View {
    let item: ShareItem
    /// Puts it into a story of one's own, the first way of every share. Nil where that is not possible.
    let story: (() -> Void)?
    /// Other places on ONVO.
    @ViewBuilder let onOnvo: () -> OnOnvo
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var copies = 0
    @State private var isCopied = false

    var body: some View {
        if let url = item.url {
            ShareTargetRow {
                if let story { ShareTargetButton(onvo: tr("share.onvoStory"), action: story) }
                ShareTargetButton(title: tr(isCopied ? "share.copied" : "share.copyLink"), icon: isCopied ? .check : .link) {
                    UIPasteboard.general.string = url.absoluteString
                    copies += 1
                    isCopied = true
                    UIAccessibility.post(notification: .announcement, argument: tr("share.copied"))
                }
                onOnvo()
                ForEach([SharePlatform.whatsApp, .messages, .x]) { button($0, url) }
                ShareTargetButton(title: tr("share.more"), icon: .shareExternal) {
                    CardShare.openSystemSheet(item.kind == .post ? [url] : [item.message, url])
                }
                ForEach([SharePlatform.facebook, .reddit, .linkedIn]) { button($0, url) }
            }
            .sensoryFeedback(.success, trigger: copies)
            .task(id: copies) {
                guard isCopied else { return }
                try? await Task.sleep(for: .seconds(2.2))
                if !Task.isCancelled { isCopied = false }
            }
        }
    }

    @ViewBuilder
    private func button(_ platform: SharePlatform, _ url: URL) -> some View {
        if let brand = platform.brand {
            ShareTargetButton(title: platform.name, brand: brand) { open(platform, url) }
        } else {
            ShareTargetButton(title: tr("share.messages"), icon: .chat) { open(platform, url) }
        }
    }

    private func open(_ platform: SharePlatform, _ link: URL) {
        guard let page = platform.url(link: link, text: item.message) else { return }
        openURL(page) { isOpen in
            if !isOpen { app.toasts.error(tr("invite.linkFailed")) }
        }
    }
}

extension ShareLinkRow where OnOnvo == EmptyView {
    init(item: ShareItem, story: (() -> Void)?) { self.init(item: item, story: story) { EmptyView() } }
}

private extension SharePlatform {
    var brand: LinkType? {
        switch self {
        case .x: .tw
        case .whatsApp: .wa
        case .facebook: .fb
        case .reddit: .rd
        case .linkedIn: .ln
        case .messages: nil
        }
    }
}
