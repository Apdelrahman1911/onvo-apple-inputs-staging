import SwiftUI

/// Keeps an open chat up to date and tells the other side what was read.
struct ChatFollowing: ViewModifier {
    let chat: ChatModel
    let isBlocked: Bool
    let isReading: Bool
    let appeared: () -> Void
    let left: () -> Void
    let changed: () -> Void
    /// The app goes away and may not come back.
    let saved: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(LiveUpdates.self) private var live
    @Environment(ChatOutbox.self) private var outbox
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.scenePhase) private var scenePhase

    private struct Receipt: Equatable {
        let isReading: Bool
        let message: String?
        let attempt: Int
    }

    private struct Block: Equatable { let wanted: Bool, shown: Bool }

    func body(content: Content) -> some View {
        content
            .onAppear(perform: appeared)
            .onDisappear(perform: left)
            // Runs again on the way back, because following somebody can have opened the chat.
            .task { await chat.load() }
            .task { await chat.findMention() }
            .task { await chat.loadPerson() }
            .task {
                for await _ in live.changes(of: chat.isDirect ? .directMessages : .groups) { await chat.refresh() }
            }
            .onChange(of: outbox.entries(in: chat.chat)) { chat.outboxChanged() }
            .onChange(of: chat.lines) { changed() }
            .onChange(of: Receipt(isReading: isReading, message: chat.unread, attempt: chat.failedReceipts), initial: true) { _, now in
                guard now.isReading, let message = now.message else { return }
                Task { if await chat.markRead(through: message) { model.inbox.wasRead(chat.chat, through: message) } }
                ChatPresence.clearNotifications(of: chat.chat)
            }
            .onChange(of: Block(wanted: isBlocked, shown: chat.isBlocked)) { _, block in
                if block.wanted != block.shown { Task { await chat.blockChanged(block.wanted) } }
            }
            .onChange(of: scenePhase) {
                switch scenePhase {
                // A new day may have begun.
                case .active: chat.show()
                case .background: saved()
                default: break
                }
            }
            .onChange(of: chat.notice) {
                guard let notice = chat.notice else { return }
                chat.notice = nil
                switch notice {
                case .actionFailed: toasts.error(tr("inbox.chat.actionFailed"))
                case .unavailable: toasts.info(tr("notif.unavailable"))
                case .networkError: toasts.error(tr("toast.networkError"))
                }
            }
    }
}
