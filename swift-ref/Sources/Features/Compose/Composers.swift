import SwiftUI
import UIKit

/// Compose a brand-new author post (`posts.originate`). Opened from the timeline
/// compose FAB.
struct ComposeView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    var onPosted: () -> Void = {}

    @State private var body0 = ""
    @State private var category: Category?
    @State private var visibility = "public"
    @State private var mediaImage: UIImage?
    @State private var selection: CatalogItem?
    @State private var posting = false
    @FocusState private var focused: Bool

    private var canPost: Bool { !body0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || mediaImage != nil || selection != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    TextField(tr("compose.placeholder"), text: $body0, axis: .vertical)
                        .font(.title3)
                        .focused($focused)
                        .frame(maxWidth: .infinity, alignment: .leading).autoDirection(body0)
                    MediaPreview(image: $mediaImage)
                    if mediaImage == nil {
                        CatalogButton(selection: $selection).disabled(posting)
                    }
                    Picker(tr("compose.visibility"), selection: $visibility) {
                        Text(tr("compose.public")).tag("public")
                        Text(tr("compose.followers")).tag("followers")
                        Text(tr("compose.private")).tag("private")
                    }
                    .pickerStyle(.menu)
                    .disabled(posting)
                }
                .padding(OnvoSpacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(tr("compose.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("replyModal.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(posting ? tr("compose.posting") : tr("compose.publish"), action: post)
                        .fontWeight(.semibold)
                        .disabled(posting || !canPost)
                }
                // Accessory bar above the keyboard: attach photo + pick a category.
                ToolbarItemGroup(placement: .keyboard) {
                    if selection == nil { MediaPickerButton(image: $mediaImage).disabled(posting) }
                    Menu {
                        Button(tr("compose.autoTopic")) { category = nil }
                        ForEach(Category.featured) { c in Button(tr("topic.\(c.rawValue)")) { category = c } }
                    } label: {
                        Label(category.map { tr("topic.\($0.rawValue)") } ?? tr("discover.topics"), systemImage: "tag").font(.subheadline)
                    }
                    Spacer()
                }
            }
            .onAppear { focused = true }
        }
    }

    private func post() {
        guard canPost, !posting else { return }
        posting = true
        Task {
            do {
                let media = if let mediaImage { try await MediaUploader.upload(image: mediaImage, kind: .messageMedia, api: model.api) } else { MediaUploader.Uploaded?.none }
                _ = try await model.api.posts.originate(body: body0, category: category?.rawValue,
                                                        mediaType: media?.type, mediaUploadId: media?.fileId, visibility: visibility, media: selection?.reference)
                onPosted(); dismiss()
            } catch let e as APIError { toasts.error(e.message) } catch { toasts.error(tr("toast.networkError")) }
            posting = false
        }
    }
}

/// Answer an anonymous inbox question (`messages.reply`) — publishes a thread.
struct AnswerComposer: View {
    let question: Message
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    /// Called with the newly-published post id + answer body, so the caller can
    /// offer to share the post right after answering.
    var onPublished: (_ postId: String, _ answer: String) -> Void = { _, _ in }

    @State private var answer = ""
    @State private var mediaImage: UIImage?
    @State private var selection: CatalogItem?
    @State private var posting = false
    @FocusState private var focused: Bool

    private var canPublish: Bool { !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    // Identity from the API — the question row is a Message
                    // whose `author` is the real sender for a non-anon question
                    // and the canned guest identity for an anon one. No local
                    // "ONVO Guest" hardcoding.
                    HStack(alignment: .top, spacing: OnvoSpacing.sm) {
                        Avatar(url: question.author?.avatarUrl, name: question.author?.name ?? "", size: 34,
                               isGuest: question.isAnonymous && question.author?.avatarUrl == nil)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(question.author?.name ?? tr("guest.name"))
                                .font(.subheadline.weight(.semibold))
                            if let body = question.body { Text(body).font(.subheadline).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(OnvoSpacing.md)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: OnvoRadius.lg))
                    if !question.flagged {
                        MediaEmbed(url: question.mediaUrl ?? "", type: question.mediaType, maxHeight: 180, media: question.media)
                    }

                    TextField(tr("compose.replyPlaceholder"), text: $answer, axis: .vertical)
                        .font(.title3).focused($focused)
                        .frame(maxWidth: .infinity).autoDirection(answer)
                    MediaPreview(image: $mediaImage)
                    if mediaImage == nil {
                        CatalogButton(selection: $selection).disabled(posting)
                    }
                }
                .padding(OnvoSpacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(tr("inbox.reply"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("replyModal.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(posting ? tr("compose.posting") : tr("replyModal.publish"), action: publish)
                        .fontWeight(.semibold)
                        .disabled(posting || !canPublish)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    if selection == nil { MediaPickerButton(image: $mediaImage).disabled(posting) }
                    Spacer()
                }
            }
            .onAppear { focused = true }
        }
    }

    private func publish() {
        guard canPublish, !posting else { return }
        posting = true
        Task {
            do {
                let media = if let mediaImage { try await MediaUploader.upload(image: mediaImage, kind: .replyMedia, api: model.api) } else { MediaUploader.Uploaded?.none }
                let res = try await model.api.messages.reply(messageId: question.id, body: answer,
                                                             mediaType: media?.type, mediaUploadId: media?.fileId, media: selection?.reference)
                onPublished(res.postId, answer); dismiss()
            } catch let e as APIError { toasts.error(e.message) } catch { toasts.error(tr("toast.networkError")) }
            posting = false
        }
    }
}

/// Quote a post with a comment (`messages.repost` with a body).
struct QuoteComposer: View {
    let message: Message
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    var onQuoted: () -> Void = {}

    @State private var body0 = ""
    @State private var posting = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                TextField(tr("compose.placeholder"), text: $body0, axis: .vertical).font(.body).focused($focused)
                    .frame(maxWidth: .infinity).autoDirection(body0)
                // Quoted card preview.
                VStack(alignment: .leading, spacing: 4) {
                    Text(message.author?.name ?? tr("guest.name")).font(.caption.weight(.semibold))
                    if let b = message.body { Text(b).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(OnvoSpacing.md)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
                Spacer()
            }
            .padding(OnvoSpacing.lg)
            .navigationTitle(tr("postMenu.quote").isEmpty ? "Quote" : tr("postMenu.quote"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("replyModal.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(posting ? tr("compose.posting") : tr("compose.publish"), action: post)
                        .disabled(posting || body0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
    }

    private func post() {
        posting = true
        // The submit deliberately outlives the sheet: if it succeeds we dismiss,
        // and a failure keeps the sheet open with the typed text + an error.
        Task {
            do {
                _ = try await model.api.messages.repost(messageId: message.id, body: body0)
                onQuoted(); dismiss()
            } catch let e as APIError { toasts.error(e.message) } catch { toasts.error(tr("toast.networkError")) }
            posting = false
        }
    }
}

/// Edit a message you authored (`messages.edit`).
struct EditMessageSheet: View {
    let message: Message
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    var onSaved: () -> Void = {}

    @State private var body0 = ""
    @State private var saving = false
    @State private var seeded = false

    var body: some View {
        NavigationStack {
            Form {
                TextField(tr("compose.placeholder"), text: $body0, axis: .vertical).lineLimit(3...10)
                    .frame(maxWidth: .infinity).autoDirection(body0)
            }
            .navigationTitle(tr("settings.profileForm.save"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("replyModal.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? tr("compose.posting") : tr("common.save"), action: save)
                        .disabled(saving || body0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { if !seeded { body0 = message.body ?? ""; seeded = true } }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        saving = true
        Task {
            do {
                _ = try await model.api.messages.edit(messageId: message.id, body: body0)
                onSaved(); dismiss()
            } catch let e as APIError { toasts.error(e.message) } catch { toasts.error(tr("toast.networkError")) }
            saving = false
        }
    }
}

/// Send an anonymous question to a user (`messages.send`). Used from a profile.
struct AskComposer: View {
    let username: String
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var mediaImage: UIImage?
    @State private var sending = false
    @State private var sent = false
    @State private var isAnonymous = true
    @FocusState private var focused: Bool

    private var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || mediaImage != nil }

    var body: some View {
        NavigationStack {
            Group {
                if sent {
                    ContentUnavailableView(tr("ask.sent"), systemImage: "checkmark.circle.fill")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                            Text(isAnonymous ? tr("ask.subheading", ["username": username])
                                             : tr("ask.subheadingNamed", ["username": username]))
                                .font(.subheadline).foregroundStyle(.secondary)
                            // Clean, full-width text — no box. The identity switch and
                            // the attach buttons live in the keyboard bar below.
                            TextField(tr("ask.placeholder"), text: $text, axis: .vertical)
                                .font(.title3).focused($focused)
                                .frame(maxWidth: .infinity).autoDirection(text)
                            MediaPreview(image: $mediaImage)
                        }
                        .padding(OnvoSpacing.lg)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .navigationTitle(tr("profile.ask"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("replyModal.cancel")) { dismiss() } }
                if !sent {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(sending ? tr("ask.sending") : tr("ask.send"), action: send)
                            .fontWeight(.semibold)
                            .disabled(sending || !canSend)
                    }
                    // Above the keyboard: attach photo + the anon/you switch.
                    ToolbarItemGroup(placement: .keyboard) {
                        MediaPickerButton(image: $mediaImage)
                        IdentityAvatarButton(isAnonymous: $isAnonymous,
                                             avatarUrl: model.status?.user.avatarUrl,
                                             name: model.status?.user.displayName ?? model.status?.user.username ?? "",
                                             size: 30)
                        Spacer()
                    }
                }
            }
            .presentationDetents([.large])
            .onAppear { focused = true }
        }
    }

    private func send() {
        sending = true
        Task {
            do {
                let media = if let mediaImage { try await MediaUploader.upload(image: mediaImage, kind: .messageMedia, api: model.api) } else { MediaUploader.Uploaded?.none }
                // Send BOTH: `mediaUploadId` is the strong path (server
                // validates via Oblien); `mediaUrl` is the fallback the
                // server uses on anon sends where it has no uid to scope
                // the namespace check with.
                _ = try await model.api.messages.send(recipient: username, body: text, isAnonymous: isAnonymous,
                                                      mediaType: media?.type,
                                                      mediaUrl: isAnonymous ? media?.url : nil,
                                                      mediaUploadId: media?.fileId)
                sent = true
            } catch let e as APIError { toasts.error(e.message) } catch { toasts.error(tr("toast.networkError")) }
            sending = false
        }
    }
}

/// A tappable avatar that *is* the identity switch for the ask, reply, and
/// story-comment composers. It shows your photo when posting as yourself and
/// crossfades to the anonymous mask when posting anonymously, with a small swap
/// badge hinting it can be toggled. The composer's placeholder/subheading carries
/// the wording, so no separate label is needed.
struct IdentityAvatarButton: View {
    @Binding var isAnonymous: Bool
    let avatarUrl: String?
    let name: String
    var size: CGFloat = 36
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(AppModel.self) private var model

    var body: some View {
        // The anonymous face is the API-declared guest avatar (`status.guestAvatarUrl`),
        // the same image used in the inbox/notifications; the drawn mask is only the
        // last-resort fallback when the API hasn't declared one.
        let anonUrl = model.status?.guestAvatarUrl
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) { isAnonymous.toggle() }
        } label: {
            // Both identities stay mounted and crossfade by opacity + scale, so the
            // photo's loaded image survives the toggle (no skeleton re-flash) and the
            // animation lands cleanly on the photo rather than a grey placeholder.
            ZStack {
                Avatar(url: avatarUrl, name: name, size: size)
                    .opacity(isAnonymous ? 0 : 1)
                    .scaleEffect(isAnonymous ? 0.7 : 1)
                Avatar(url: anonUrl, name: OnvoConfig.Brand.guestName, size: size, isGuest: anonUrl == nil)
                    .opacity(isAnonymous ? 1 : 0)
                    .scaleEffect(isAnonymous ? 1 : 0.7)
            }
            // A small brand "swap" badge so the avatar reads as a switch even
            // without a text label.
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: size * 0.3, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size * 0.5, height: size * 0.5)
                    .background(OnvoColor.brand, in: Circle())
                    .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 1.5))
                    // .offset is NOT mirrored by layout direction, so flip x in RTL to
                    // keep the badge hanging off the leading-bottom corner either way.
                    .offset(x: layoutDirection == .rightToLeft ? -3 : 3, y: 3)
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: isAnonymous)
        .accessibilityLabel(tr(isAnonymous ? "compose.anon" : "compose.named"))
        .accessibilityHint(tr("compose.switchIdentity"))
        .accessibilityAddTraits(.isButton)
    }
}
