import SwiftUI

/// A 1:1 DM conversation: message bubbles (mine trailing/brand, peer leading)
/// with a glass composer bar. Marks the conversation read on open.
struct DMThreadView: View {
    let userId: String
    let username: String

    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @State private var messages: [DirectMessage] = []
    @State private var cursor: String?
    @State private var hasMore = true
    @State private var loading = false
    @State private var draft = ""
    @State private var sending = false
    @State private var failed = false
    @State private var loaded = false

    private var myId: String? { model.status?.user.id }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: OnvoSpacing.sm) {
                        if loading {
                            ProgressView()
                        } else if failed {
                            Button(tr("timeline.retry")) { Task { await loadMore(reset: !loaded) } }
                        } else if hasMore && !messages.isEmpty {
                            Button(tr("dm.earlier")) { Task { await loadMore() } }
                        }
                        ForEach(messages) { message in
                            bubble(message).id(message.id)
                        }
                    }
                    .padding(.horizontal, OnvoSpacing.md)
                    .padding(.vertical, OnvoSpacing.sm)
                }
                .onChange(of: messages.last?.id) {
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            composer
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(username.isEmpty ? tr("dm.title") : "@\(username)")
        .toolbar {
            Button { Task { await loadMore(reset: true) } } label: { Image(systemName: "arrow.clockwise") }
                .accessibilityLabel(tr("dm.refresh")).disabled(loading || sending)
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadMore(reset: true)
        }
    }

    private func bubble(_ message: DirectMessage) -> some View {
        let mine = message.senderId == myId && myId != nil
        return HStack {
            if mine { Spacer(minLength: 40) }
            Text(message.body ?? tr("dm.attachment"))
                .font(.body)
                .foregroundStyle(mine ? Color.white : Color.primary)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(
                    mine ? AnyShapeStyle(OnvoColor.brandGradient) : AnyShapeStyle(Color(.secondarySystemBackground)),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
            if !mine { Spacer(minLength: 40) }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    private var composer: some View {
        HStack(spacing: OnvoSpacing.sm) {
            TextField(tr("dm.message"), text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .disabled(sending)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Color(.secondarySystemBackground), in: Capsule())
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .glass(.tinted(OnvoColor.brand), in: Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || !loaded || loading || sending)
        }
        .padding(.horizontal, OnvoSpacing.md).padding(.vertical, OnvoSpacing.sm)
        .background(.bar)
    }

    private func loadMore(reset: Bool = false) async {
        guard (reset || hasMore), !loading, !sending else { return }
        let after = reset ? nil : cursor
        loading = true
        failed = false
        defer { loading = false }
        do {
            let page = try await model.api.dms.thread(userId: userId, cursor: after)
            guard !Task.isCancelled else { return }
            var ids = Set(reset ? [] : messages.map(\.id))
            let older = page.items.reversed().filter { ids.insert($0.id).inserted }
            if reset { messages = older } else { messages.insert(contentsOf: older, at: 0) }
            cursor = page.nextCursor
            hasMore = page.hasMore && cursor != nil && cursor != after
            loaded = true
            if reset {
                try? await model.api.dms.read(userId: userId)
                await model.refreshStatus()
            }
        } catch { if !Task.isCancelled { failed = true } }
    }

    private func send() {
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let sender = myId, !body.isEmpty, !sending, loaded, !loading else { return }
        guard body.utf16.count <= 5000 else { toasts.error(tr("dm.long")); return }
        sending = true
        Task {
            defer { sending = false }
            do {
                let id = try await model.api.dms.send(recipient: userId, body: body)
                guard myId == sender else { return }
                if !messages.contains(where: { $0.id == id }) {
                    messages.append(DirectMessage(id: id, senderId: sender, body: body))
                }
                draft = ""
            } catch {
                toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
            }
        }
    }
}
