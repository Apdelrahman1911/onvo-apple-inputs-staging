import SwiftUI

/// The own address as a code to scan, to copy and to share.
struct MyLinkView: View {
    @Environment(AppModel.self) private var app
    @State private var model: MyLinkModel?
    @State private var detent = PresentationDetent.medium
    private var leave = ShareExit()

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("mylink.title"))
            ScrollView {
                content
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.top, OnvoSpacing.sm)
                    .padding(.bottom, OnvoSpacing.xxl)
                    .readableWidth(480)
            }
        }
        .background(OnvoColor.sheet)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .task(id: app.status?.user.username) {
            guard let user = app.status?.user, let name = user.username, !name.isEmpty else { return }
            let current = MyLinkModel(user: user, username: name, api: app.api)
            model = current
            await current.load()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let user = app.status?.user {
            if user.username?.isEmpty ?? true {
                EmptyState(icon: .link, title: tr("mylink.noUsername")) {
                    OnvoButton(tr("mylink.chooseUsername")) { leave { router in router.open(Route.settings(.account)) } }
                }
            } else if let model {
                MyLinkContent(model: model) { detent = .large }
            }
        } else {
            EmptyState(art: .broken, title: tr("mylink.error")) {
                OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, task: { await app.refreshStatus() })
            }
        }
    }
}

private struct MyLinkContent: View {
    let model: MyLinkModel
    /// The large code needs the whole height.
    let expand: () -> Void
    @State private var sharing: Sharing?
    @Environment(ToastCenter.self) private var toasts

    private enum Sharing: String, Identifiable {
        case card, messageLink
        var id: Self { self }
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            MyLinkCard(model: model, expand: expand)
            CopyLinkButton(url: model.url, title: tr("share.copyLink"), done: tr("mylink.copied"), size: .large, fullWidth: true)
            FlowingPair {
                ShareLink(item: model.url) { OnvoButtonLabel(tr("id.share"), icon: .share) }
                    .buttonStyle(.onvo(.secondary, fullWidth: true))
                OnvoButton(tr("id.download"), icon: .download, kind: .secondary, fullWidth: true, task: save)
            }
            GroupedSection(isRaised: true) {
                ActionRow(tr("share.tryCardTitle"), detail: tr("share.tryCardSub"), icon: .sparkles, accessory: .chevron) { sharing = .card }
                ActionRow(tr("inbox.link.title"), icon: .incognito, accessory: .chevron) { sharing = .messageLink }
                ActionRow(tr(model.test == .sent ? "id.testSent" : "id.testSend"), icon: model.test == .sent ? .check : .send,
                          isLoading: model.test == .sending) { Task { await test() } }
                    .disabled(model.test == .sent)
            }
        }
        .sheet(item: $sharing) { sharing in
            switch sharing {
            case .card: ShareSheet(item: .profile(model.person), opensPictures: true)
            case .messageLink: ShareSheet(item: .messageLink(model.person))
            }
        }
    }

    private func save() async {
        guard let code = model.code else { return }
        await toasts.save(code, denied: tr("mylink.photosDenied"))
    }

    private func test() async {
        do {
            try await model.sendTest()
            Haptics.play(.success)
            UIAccessibility.post(notification: .announcement, argument: tr("id.testSent"))
        } catch {
            toasts.failure(error)
        }
    }
}

/// Two equal buttons beside each other, or below each other when their words are long.
private struct FlowingPair<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: OnvoSpacing.sm) { content() }
            VStack(spacing: OnvoSpacing.sm) { content() }
        }
    }
}

/// Who it is, the code, and the address in words. A tap makes the code as large as the sheet allows.
private struct MyLinkCard: View {
    let model: MyLinkModel
    let expand: () -> Void
    @State private var isLarge = false

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            HStack(spacing: OnvoSpacing.md) {
                Avatar(url: model.person.avatarUrl, name: model.person.name, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    MemberName(model.person.name, badges: model.person.badgeMarks).foregroundStyle(OnvoColor.text)
                    Text(verbatim: OnvoFormat.leftToRight(MemberAddress.text(model.url)))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            Button(action: toggle) { code }
                .buttonStyle(PressableButtonStyle(scale: 0.98))
                .accessibilityLabel(tr("mylink.qrLabel", ["username": model.username]))
                .accessibilityAddTraits(.isImage)
                .accessibilityShowsLargeContentViewer { Label(tr("mylink.qr"), onvo: .qrCode) }
        }
        .padding(OnvoSpacing.lg)
        .cardSurface(isRaised: true)
        .brightScreen(isLarge)
    }

    private var code: some View {
        Group {
            if let picture = model.code {
                Image(uiImage: picture).resizable().interpolation(.high).scaledToFit()
            } else {
                SkeletonBox().aspectRatio(1, contentMode: .fit).skeleton()
            }
        }
        .frame(maxWidth: isLarge ? 400 : 220)
        .background(Color.white)
        .onvoCorners(OnvoRadius.xl)
    }

    private func toggle() {
        if !isLarge { expand() }
        withOnvoAnimation { isLarge.toggle() }
    }
}

#if DEBUG
#Preview("Link") { Color.clear.sheet(isPresented: .constant(true)) { MyLinkView() }.previewsApp() }
#endif
