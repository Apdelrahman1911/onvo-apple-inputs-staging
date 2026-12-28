import PhotosUI
import SwiftUI

/// Writes a message that hides its sender. Guests can use it too. Whoever has an account may add
/// a photo, or sign the message after all.
struct AskEditor: View {
    let person: Author
    @Bindable var model: AskModel
    /// The first message of a guest was sent: a good moment to offer an account.
    let onInvite: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Starts off every time and is never remembered: nobody may sign a message by accident.
    @State private var isNamed = false
    @State private var pick: PhotosPickerItem?
    @State private var photoFailed = false
    @State private var explains = false
    @AppStorage("onvo_ask_join_shown") private var hasInvited = false
    @FocusState private var isWriting: Bool

    private var isSending: Bool { model.phase == .sending }

    var body: some View {
        page
            .readableWidth()
            .safeAreaInset(edge: .bottom, spacing: 0) { tools }
            .composerBar(tr(isNamed ? "dm.message" : "ask.title"), action: tr("ask.box.send"), isReady: model.canSend,
                         isBusy: isSending, canCancel: !isSending, onCancel: { dismiss() }, onAction: send)
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
            .interactiveDismissDisabled(isSending)
            .onAppear { isWriting = true }
            .onChange(of: pick) { _, item in load(item) }
            .alert(tr("media.pickFailed"), isPresented: $photoFailed) { Button(tr("common.close"), role: .cancel) {} }
            .sheet(isPresented: $explains) { AskPrivacySheet() }
    }

    private var page: some View {
        GeometryReader { area in
            ScrollView {
                fields
                    .padding(.horizontal, OnvoSpacing.page)
                    .padding(.vertical, OnvoSpacing.md)
                    // The whole empty page is the text field.
                    .frame(minHeight: area.size.height, alignment: .top)
                    .contentShape(Rectangle())
                    .onTapGesture { isWriting = true }
                    .disabled(isSending)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            HStack(alignment: .top, spacing: 10) {
                face
                VStack(alignment: .leading, spacing: 2) {
                    FlowLayout(spacing: 6, lineSpacing: 0) {
                        sender
                        Icon(.chevronRight, size: 13).foregroundStyle(OnvoColor.textTertiary).frame(minHeight: 28)
                        Text(verbatim: person.name)
                            .onvoFont(.callout, weight: .semibold)
                            .foregroundStyle(OnvoColor.textSecondary)
                            .lineLimit(1)
                            .frame(minHeight: 28)
                    }
                    ComposerField(text: $model.text, prompt: tr("ask.box.placeholder"))
                        .focused($isWriting)
                        .accessibilityLabel(tr("profile.sendAnonymous"))
                }
            }
            if isNamed {
                InfoNote(tr("ask.subheadingNamed", ["username": person.username]), icon: .eye, tone: .warning).transition(.opacity)
            }
            if let photo = model.photo { attached(photo) }
            if let problem = model.problem { Hint(tr(problem.key), icon: .alert, tone: .danger) }
        }
        .onvoAnimation(OnvoMotion.control, value: isNamed)
    }

    // MARK: Who writes

    @ViewBuilder
    private var face: some View {
        if isNamed, let user = app.status?.user {
            Avatar(url: user.avatarUrl, name: name(user), size: PostFace.size)
        } else {
            GuestAvatar(size: PostFace.size)
        }
    }

    /// Without an account there is no name to sign with, so there is nothing to choose.
    @ViewBuilder
    private var sender: some View {
        if app.isMember, let user = app.status?.user {
            Menu {
                Picker(tr("ask.box.who.title"), selection: $isNamed) {
                    choice(tr("ask.box.anonymous"), tr("ask.hidden"), .incognito).tag(false)
                    choice(name(user), tr("ask.subheadingNamed", ["username": person.username]), .person).tag(true)
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 4) {
                    senderName(isNamed ? name(user) : tr("ask.box.anonymous"))
                    Icon(.chevronDown, size: 12, relativeTo: .footnote).foregroundStyle(OnvoColor.textTertiary)
                }
                .touchHeight(from: 28)
            }
            .sensoryFeedback(.selection, trigger: isNamed)
        } else {
            senderName(tr("ask.box.anonymous"))
        }
    }

    private func senderName(_ name: String) -> some View {
        Text(verbatim: name)
            .onvoFont(.callout, weight: .semibold)
            .foregroundStyle(OnvoColor.text)
            .lineLimit(1)
            .frame(minHeight: 28)
    }

    private func choice(_ title: String, _ explanation: String, _ icon: OnvoIcon) -> some View {
        Label {
            Text(verbatim: title)
            Text(verbatim: explanation)
        } icon: {
            Image(onvo: icon)
        }
    }

    private func name(_ user: Status.User) -> String { user.displayName ?? user.username ?? "" }

    // MARK: Around the text

    private func attached(_ photo: UIImage) -> some View {
        Image(uiImage: photo)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 260)
            .onvoCorners(OnvoRadius.xl)
            .artEdge(OnvoRadius.xl)
            .overlay(alignment: .topTrailing) {
                IconButton(.close, label: tr("replyModal.removeMedia"), surface: .onArt, size: 32) { model.photo = nil }
                    .padding(OnvoSpacing.xs)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tr("media.photo"))
    }

    private var tools: some View {
        HStack(spacing: OnvoSpacing.md) {
            // Uploads need an account.
            if app.isMember, model.photo == nil {
                PhotosPicker(selection: $pick, matching: .images) {
                    Icon(.image, size: 24)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(OnvoColor.text)
                        .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                        .glass(.regular, in: Circle(), interactive: true)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(tr("editProfile.photo.choose"))
            }
            Spacer(minLength: 0)
            if !isNamed { privacy }
        }
        .overlay(alignment: .topTrailing) {
            // Above the button, which needs the place in the row.
            AskCounter(text: model.text).alignmentGuide(.top) { $0[.bottom] + OnvoSpacing.sm }
        }
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.vertical, OnvoSpacing.sm)
        .readableWidth()
        .disabled(isSending)
    }

    private var privacy: some View {
        Button { explains = true } label: {
            HStack(spacing: 6) {
                Icon(.lock, size: 15, relativeTo: .footnote)
                Text(tr("ask.box.who.title")).onvoLabelFont(.meta, weight: .semibold).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            }
            .foregroundStyle(OnvoColor.text)
            .padding(.horizontal, 14)
            .frame(minHeight: OnvoSize.touch)
            .glass(.regular, in: Capsule(), interactive: true)
        }
        .buttonStyle(.pressable)
        .transition(.opacity)
    }

    // MARK: Sending

    private func send() {
        let isNamed = isNamed
        Task {
            guard await model.send(to: person.id, isAnonymous: !isNamed) else { return }
            if !app.isMember, !hasInvited {
                hasInvited = true
                // This says that the message was sent, and takes the place of the editor.
                return onInvite()
            }
            // The same whether it arrived or was dropped.
            app.toasts.show(Toast(title: tr(isNamed ? "ask.sent" : "ask.box.sent"),
                                  detail: app.isMember && !isNamed ? tr("ask.box.follow") : nil, style: .success))
            dismiss()
        }
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        pick = nil
        Task {
            let image = await PickedPhoto.load(item)
            if let image { model.photo = image } else { photoFailed = true }
        }
    }
}

/// The characters that are left, once there are only a few.
private struct AskCounter: View {
    let text: String

    var body: some View {
        if let left = AskRules.remaining(text) {
            Text(verbatim: "\(left)")
                .onvoFont(.meta)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(left)))
                .foregroundStyle(left == 0 ? OnvoColor.danger : OnvoColor.textSecondary)
                .accessibilityLabel(tr("ask.box.left", ["count": left]))
        }
    }
}
