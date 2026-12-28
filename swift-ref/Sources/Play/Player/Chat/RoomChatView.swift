import SwiftUI
import OnvoPlay

/// The room's chat: one log per conversation, and the field to write in.
struct RoomChatView: View {
    let ui: PlayerUI

    var body: some View {
        if let room = ui.room {
            VStack(spacing: 0) {
                ConversationBar(ui: ui, room: room)
                ChatLog(ui: ui, room: room)
                ChatComposer(ui: ui)
            }
            .onAppear { ui.session.chat.isVisible = true }
            .onDisappear { ui.session.chat.isVisible = false }
        } else {
            ScrollView {
                EmptyState(icon: .chat, title: tr("player.chat.title"), message: tr("player.chat.joinHint")) {
                    OnvoButton(tr("player.chat.find")) { ui.session.panel = .room }
                }
            }
        }
    }
}

/// Room, group, and everybody this player can write to alone.
private struct ConversationBar: View {
    let ui: PlayerUI
    let room: RoomSnapshot

    private var chat: RoomChatModel { ui.session.chat }

    var body: some View {
        // With the room alone there is nothing to choose.
        if chat.conversations.count > 1 {
            ScrollViewReader { proxy in
                ChipRow {
                    ForEach(chat.conversations, id: \.self) { target in
                        Chip(PlayerText.conversation(target, in: room, name: ui.session.name),
                             isOn: chat.target == target) { chat.target = target }
                            .overlay(alignment: .topTrailing) {
                                if chat.unreadTargets.contains(target) { UnreadDot() }
                            }
                            .accessibilityValue(chat.unreadTargets.contains(target) ? tr("player.a11y.unread") : "")
                            .id(target)
                    }
                }
                .onAppear { proxy.scrollTo(chat.target, anchor: .center) }
                .onChange(of: chat.target) { _, target in withOnvoAnimation { proxy.scrollTo(target, anchor: .center) } }
            }
            .padding(.vertical, OnvoSpacing.xs)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tr("player.chat.conversation"))
        }
    }
}

private struct ChatLog: View {
    let ui: PlayerUI
    let room: RoomSnapshot
    @State private var isEndVisible = true
    /// Runs while the log moves to the end. During that the end is out of sight for a moment,
    /// and in a busy chat the next message would look like one the reader scrolled away from.
    @State private var settling: Task<Void, Never>?
    @State private var hasNew = false
    @State private var report: PlayerReport?
    @State private var blocking: Author?
    /// The message that a quote led to, for a moment.
    @State private var highlighted: String?
    private static let end = "end"

    private var chat: RoomChatModel { ui.session.chat }

    var body: some View {
        let rows = chat.lines()
        let scene = ChatScene(viewer: room.selfID, isGroup: true, isOpen: chat.takesReactions && chat.availability == .ready, isKept: false)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        RoomMessageRow(ui: ui, line: row, scene: scene, isHighlighted: highlighted == row.id,
                                       report: $report, blocking: $blocking) { show($0, among: rows, proxy) }
                            .id(row.id)
                    }
                    // Tells whether the newest message is on the screen.
                    Color.clear
                        .frame(height: 1)
                        .id(Self.end)
                        .onAppear { isEndVisible = true; hasNew = false }
                        .onDisappear { isEndVisible = false }
                }
                .padding(.vertical, OnvoSpacing.sm)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .overlay { if rows.isEmpty { empty } }
            .overlay(alignment: .bottom) { if hasNew { newMessages(proxy) } }
            .onChange(of: rows.last?.id) { _, id in
                guard id != nil else { return }
                if isEndVisible || settling != nil || rows.last?.isMine == true { scroll(proxy) } else { hasNew = true }
            }
            .onChange(of: chat.target) { hasNew = false; proxy.scrollTo(Self.end, anchor: .bottom) }
        }
        .onvoAnimation(OnvoMotion.control, value: hasNew)
        .playerReport($report, session: ui.session)
        .confirmsBlock($blocking)
    }

    private var empty: some View {
        VStack(spacing: 4) {
            Text(tr("player.chat.empty")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            Text(tr("player.chat.notSaved")).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary)
        }
        .multilineTextAlignment(.center)
        .padding(OnvoSpacing.xl)
        .allowsHitTesting(false)
    }

    private func newMessages(_ proxy: ScrollViewProxy) -> some View {
        OnvoButton(tr("player.chat.newMessages"), icon: .arrowDown, size: .small) { scroll(proxy) }
            .padding(.bottom, OnvoSpacing.sm)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    /// Leads from a quote to its message, if it is still there.
    private func show(_ quote: ChatQuote, among rows: [ChatLine], _ proxy: ScrollViewProxy) {
        guard let row = rows.first(where: { $0.message.id == quote.id }) else { return }
        withOnvoAnimation(OnvoMotion.control) { proxy.scrollTo(row.id, anchor: .center) }
        highlighted = row.id
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if highlighted == row.id { highlighted = nil }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        settling?.cancel()
        settling = Task {
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            settling = nil
        }
        withOnvoAnimation(OnvoMotion.control) { proxy.scrollTo(Self.end, anchor: .bottom) }
    }
}
