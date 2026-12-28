import SwiftUI

/// Says out loud what other people see happen: messages of the player, chat and voice.
/// Joins, leaves and the end of a room arrive as messages of the player.
struct PlayerAnnouncer: View {
    let ui: PlayerUI
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var session: PlaySession { ui.session }

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: session.notice?.id) { say(session.notice?.text) }
            .onChange(of: session.isSwitching) { if $1 { say(tr("player.switch.status")) } }
            .onChange(of: session.hostReturn) { say($1.map { tr($0.isMine ? "player.host.yours" : "player.host.away") }) }
            .onChange(of: session.release?.version) {
                say($1.map { tr("player.release.available", ["version": $0]) })
            }
            .onChange(of: session.chat.entries.last?.id) { announceMessage() }
            .onChange(of: session.voice.mic) { old, new in
                if new == .live { say(tr("player.voice.micOn")) } else if old == .live { say(tr("player.voice.micOff")) }
            }
            .onChange(of: session.voice.micIssue) { say($1.map { tr(PlayerWords.voiceIssue($0)) }) }
            .onChange(of: session.voice.link) { _, link in
                if case .failed(let issue) = link { say(tr(PlayerWords.voiceIssue(issue))) }
            }
    }

    /// What is on the screen, or would float over the game. Private messages only in their open conversation.
    private func announceMessage() {
        let chat = session.chat
        guard let entry = chat.entries.last, !entry.isMine, !chat.isHidden(entry) else { return }
        let isPrivate = if case .direct = entry.conversation { true } else { false }
        let isOpen = chat.isVisible && chat.target == entry.conversation
        guard isOpen || (ui.showsFloatingChat && !isPrivate) else { return }
        say(tr("player.a11y.message", ["name": entry.senderName, "text": entry.message.text, "time": PlayerText.time(entry.sentAt)]),
            waits: true)
    }

    /// - Parameter waits: does not cut off what is being read. A busy chat would never let VoiceOver finish.
    private func say(_ text: String?, waits: Bool = false) {
        guard voiceOver, let text else { return }
        var words = AttributedString(text)
        if waits { words.accessibilitySpeechAnnouncementPriority = .low }
        AccessibilityNotification.Announcement(words).post()
    }
}
