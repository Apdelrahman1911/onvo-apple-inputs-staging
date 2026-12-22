import SwiftUI
import PhotosUI
import UIKit

/// Story comments — clean borderless list (nested replies) with like + reply +
/// add-comment composer.
struct StoryCommentsSheet: View {
    let storyId: String
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var comments: [StoryComment] = []
    @State private var loading = true
    @State private var draft = ""
    @State private var replyingTo: StoryComment?
    @State private var pending: [PendingComment] = []
    @State private var sending = false
    @State private var commentAnon = false
    @FocusState private var composerFocused: Bool

    private struct PendingComment: Identifiable, Equatable {
        let id = UUID().uuidString
        let body: String
        let parentId: String?
        var isAnonymous = false
        var failed = false
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                        ForEach(renderItems) { item in
                            switch item {
                            case .comment(let c, let d): commentRow(c, depth: d)
                            case .pending(let p, let d): pendingRow(p, depth: d)
                            }
                        }
                    }
                    .padding(.horizontal, OnvoSpacing.md)
                    .padding(.vertical, OnvoSpacing.md)
                }
                .overlay { if comments.isEmpty, pending.isEmpty, !loading { ContentUnavailableView("No comments yet", systemImage: "text.bubble") } }
                .overlay(alignment: .top) { if loading { ProgressView().padding(.top, OnvoSpacing.lg) } }
                composer
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("common.done")) { dismiss() } } }
            // Resolve Route.profile pushes inside the sheet's own stack (like the
            // viewers sheet) so tapping an author never fights the story's cover.
            .onvoDestinations()
        }
        .presentationDetents([.medium, .large])
        .task { comments = (try? await model.api.stories.comments(storyId: storyId)) ?? []; loading = false }
    }

    private func commentRow(_ c: StoryComment, depth: Int) -> some View {
        // Real authors open their profile (via avatar + name); anonymous "guest"
        // comments have no profile to open, so they stay unlinked.
        let canOpen = !c.isAnonymous && !c.author.username.isEmpty
        return HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            profileLink(c.author.username, enabled: canOpen) {
                Avatar(url: c.isAnonymous ? model.status?.guestAvatarUrl : c.author.avatarUrl,
                       name: c.isAnonymous ? tr("guest.name") : c.author.name, size: 32,
                       isGuest: c.isAnonymous && model.status?.guestAvatarUrl == nil)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    profileLink(c.author.username, enabled: canOpen) {
                        Text(c.isAnonymous ? tr("guest.name") : c.author.name).font(.footnote.weight(.semibold))
                    }
                    Text(RelativeTime.short(c.createdAt)).font(.caption2).foregroundStyle(.secondary)
                }
                Text(c.body).font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading).autoDirection(c.body)
                Button(tr("stories.reply")) { startReply(c) }
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary).buttonStyle(.plain)
            }
            Spacer(minLength: OnvoSpacing.sm)
            Button { Task { await toggleLike(c) } } label: {
                VStack(spacing: 1) {
                    Image(systemName: c.liked ? "heart.fill" : "heart").font(.footnote)
                        .foregroundStyle(c.liked ? OnvoColor.likeActive : .secondary)
                    if c.likes > 0 { Text("\(c.likes)").font(.caption2).foregroundStyle(.secondary) }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, CGFloat(min(depth, 3)) * 22)
    }

    /// Wrap identity (avatar / name) in a tap target that pushes the author's
    /// profile — but only when it's a real, resolvable account (not a guest).
    @ViewBuilder
    private func profileLink<Content: View>(_ username: String, enabled: Bool,
                                            @ViewBuilder content: () -> Content) -> some View {
        if enabled {
            NavigationLink(value: Route.profile(username: username)) { content() }
                .buttonStyle(.plain)
        } else {
            content()
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let replyingTo {
                HStack(spacing: 6) {
                    Text(tr("stories.replyingTo", ["name": replyingTo.author.name]))
                        .font(.caption).foregroundStyle(.secondary)
                    Button { self.replyingTo = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                    Spacer()
                }
                .padding(.horizontal, OnvoSpacing.md)
                .padding(.top, OnvoSpacing.sm)
            }
            HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
                IdentityAvatarButton(isAnonymous: $commentAnon,
                                     avatarUrl: model.status?.user.avatarUrl,
                                     name: model.status?.user.displayName ?? model.status?.user.username ?? "",
                                     size: 34)
                TextField(commentAnon ? tr("stories.addCommentAnon") : tr("stories.addComment"),
                          text: $draft, axis: .vertical).lineLimit(1...4)
                    .focused($composerFocused)
                    .frame(maxWidth: .infinity).autoDirection(draft)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: Capsule())
                Button(action: send) {
                    Group {
                        if sending { ProgressView().tint(.white) }
                        else { Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(.white) }
                    }
                    .frame(width: 36, height: 36).glass(.tinted(OnvoColor.brand), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || sending)
            }
            .padding(.horizontal, OnvoSpacing.md).padding(.vertical, OnvoSpacing.sm)
        }
    }

    private enum RenderItem: Identifiable {
        case comment(StoryComment, Int)
        case pending(PendingComment, Int)
        var id: String {
            switch self {
            case .comment(let c, _): return "c-\(c.id)"
            case .pending(let p, _): return "p-\(p.id)"
            }
        }
    }

    /// Flattened comment tree with pending items nested UNDER their parent at the
    /// right depth (a reply-to-comment appears in place, not as a new top-level
    /// comment at the bottom). Top-level pending comments go last.
    private var renderItems: [RenderItem] {
        var out: [RenderItem] = []
        func walk(_ list: [StoryComment], _ depth: Int) {
            for c in list {
                out.append(.comment(c, depth))
                walk(c.replies, depth + 1)
                for p in pending where p.parentId == c.id { out.append(.pending(p, depth + 1)) }
            }
        }
        walk(comments, 0)
        for p in pending where p.parentId == nil { out.append(.pending(p, 0)) }
        return out
    }
    private func startReply(_ c: StoryComment) {
        replyingTo = c
        composerFocused = true
    }
    private func toggleLike(_ c: StoryComment) async {
        do {
            _ = c.liked ? try await model.api.stories.unlikeComment(commentId: c.id)
                        : try await model.api.stories.likeComment(commentId: c.id)
            comments = (try? await model.api.stories.comments(storyId: storyId)) ?? comments
        } catch {
            toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }
    /// Optimistic: show the comment immediately (dimmed), confirm or mark failed.
    private func send() {
        let body = draft.trimmingCharacters(in: .whitespaces); guard !body.isEmpty, !sending else { return }
        let p = PendingComment(body: body, parentId: replyingTo?.id, isAnonymous: commentAnon)
        draft = ""; replyingTo = nil
        pending.append(p); sending = true
        Task { await deliver(p.id); sending = false }
    }
    private func deliver(_ id: String) async {
        guard let idx = pending.firstIndex(where: { $0.id == id }) else { return }
        pending[idx].failed = false
        let p = pending[idx]
        do {
            _ = try await model.api.stories.addComment(storyId: storyId, body: p.body, parentCommentId: p.parentId, isAnonymous: p.isAnonymous)
            pending.removeAll { $0.id == id }
            comments = (try? await model.api.stories.comments(storyId: storyId)) ?? comments
        } catch {
            if let i = pending.firstIndex(where: { $0.id == id }) { pending[i].failed = true }
        }
    }

    private func pendingRow(_ p: PendingComment, depth: Int) -> some View {
        // An anonymous comment previews as the guest identity, not your account —
        // matching what the server returns once it confirms.
        let name = p.isAnonymous ? tr("guest.name") : (model.status?.user.displayName ?? model.status?.user.username ?? "")
        return HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            Avatar(url: p.isAnonymous ? model.status?.guestAvatarUrl : model.status?.user.avatarUrl, name: name, size: 32,
                   isGuest: p.isAnonymous && model.status?.guestAvatarUrl == nil)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.footnote.weight(.semibold))
                Text(p.body).font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading).autoDirection(p.body)
                if p.failed {
                    HStack(spacing: OnvoSpacing.md) {
                        Label(tr("reply.failed"), systemImage: "exclamationmark.circle").foregroundStyle(.red)
                        Button(tr("common.retry")) { Task { await deliver(p.id) } }.fontWeight(.semibold)
                        Button(tr("common.cancel")) { pending.removeAll { $0.id == p.id } }.foregroundStyle(.secondary)
                    }
                    .font(.caption).buttonStyle(.plain)
                } else {
                    Text(tr("reply.sending")).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, CGFloat(min(depth, 3)) * 22)
        .opacity(p.failed ? 1 : 0.45)
    }
}

/// Story viewers list (own story) — who viewed, and whether they liked.
struct StoryViewersSheet: View {
    let storyId: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var viewers: [StoryViewer] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                if loading {
                    // Skeleton rows while the viewers list loads, instead of a blank sheet.
                    ForEach(0..<6, id: \.self) { _ in viewerSkeletonRow() }
                } else {
                    ForEach(viewers) { v in
                        // A registered viewer's row opens their profile (pushed inside the
                        // sheet so it never conflicts with the story's full-screen cover).
                        if let u = v.user, !u.username.isEmpty {
                            NavigationLink(value: Route.profile(username: u.username)) { viewerRow(v) }
                                .buttonStyle(.plain)
                        } else {
                            viewerRow(v)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .overlay { if viewers.isEmpty, !loading { ContentUnavailableView("No views yet", systemImage: "eye") } }
            .navigationTitle("Viewers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("common.done")) { dismiss() } } }
            .onvoDestinations()
        }
        .presentationDetents([.medium, .large])
        .task { viewers = (try? await model.api.stories.viewers(storyId: storyId)) ?? []; loading = false }
    }

    private func viewerRow(_ v: StoryViewer) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            Avatar(url: v.user?.avatarUrl, name: v.user?.name ?? OnvoConfig.Brand.guestName, size: 38, isGuest: v.user == nil)
            Text(v.user?.name ?? tr("guest.name")).font(.subheadline)
            Spacer()
            if v.liked { Image(systemName: "heart.fill").foregroundStyle(OnvoColor.likeActive).font(.caption) }
            Text(RelativeTime.short(v.viewedAt)).font(.caption2).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    /// Placeholder row shown while the viewers list loads (skeleton avatar + name).
    private func viewerSkeletonRow() -> some View {
        HStack(spacing: OnvoSpacing.md) {
            Circle().fill(Color(.tertiarySystemFill)).frame(width: 38, height: 38)
            Capsule().fill(Color(.tertiarySystemFill)).frame(width: 120, height: 11)
            Spacer()
            Capsule().fill(Color(.tertiarySystemFill)).frame(width: 32, height: 9)
        }
        .contentShape(Rectangle())
        .skeleton()
    }
}

/// Create a story — pick a photo, add a caption, post. (The repo has no real
/// media-upload pipeline — web sends an ephemeral blob URL — so iOS uploads a
/// downscaled JPEG data URL as a best-effort match.)
struct AddStorySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    var onCreated: () -> Void = {}

    @State private var pick: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var storyCrop: CropCandidate?
    @State private var caption = ""
    @State private var posting = false

    var body: some View {
        NavigationStack {
            VStack(spacing: OnvoSpacing.md) {
                PhotosPicker(selection: $pick, matching: .images) {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(maxWidth: .infinity).frame(height: 360).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous))
                    } else {
                        VStack(spacing: OnvoSpacing.sm) {
                            Image(systemName: "photo.badge.plus").font(.system(size: 40))
                            Text("Choose a photo").font(.subheadline)
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).frame(height: 360)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: OnvoRadius.xl, style: .continuous))
                    }
                }
                TextField("Caption (optional)", text: $caption, axis: .vertical).lineLimit(1...3)
                Spacer()
            }
            .padding(OnvoSpacing.lg)
            .navigationTitle("New story")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("replyModal.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(posting ? tr("compose.posting") : tr("compose.publish")) { Task { await post() } }
                        .disabled(posting || image == nil)
                }
            }
            .onChange(of: pick) { _, item in Task { await load(item) } }
            .fullScreenCover(item: $storyCrop) { c in
                ImageCropper(image: c.image, aspect: 9.0 / 16.0, targetWidth: 1080) { image = $0 }
            }
        }
    }

    private func load(_ item: PhotosPickerItem?) async {
        guard let data = try? await item?.loadTransferable(type: Data.self), let ui = UIImage(data: data) else { return }
        storyCrop = CropCandidate(image: ui)
    }
    private func post() async {
        guard let image else { toasts.error("Could not read image."); return }
        posting = true
        do {
            let uploaded = try await MediaUploader.upload(image: image, kind: .story, api: model.api)
            _ = try await model.api.stories.create(uploadId: uploaded.fileId, caption: caption.isEmpty ? nil : caption)
            onCreated(); dismiss()
        } catch {
            toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
        posting = false
    }
}

