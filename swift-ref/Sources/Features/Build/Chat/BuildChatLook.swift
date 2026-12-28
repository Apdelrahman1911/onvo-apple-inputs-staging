import MindwireChatKit
import SwiftUI

/// The MindWire chat in the clothes of ONVO: its typeface, colors, icons and words.
extension View {
    func buildChatLook() -> some View { modifier(BuildChatLook()) }
}

private struct BuildChatLook: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 16.5

    func body(content: Content) -> some View {
        content
            .chatMode(.assistant)
            .chatFeatures([.attachments, .camera, .thinking])
            .chatTheme(theme)
            .chatSymbols { BuildSymbols.image($0) }
            .chatComposerIcon { icon, size in
                switch icon {
                case .send: Icon(.arrowUp, size: 21)
                case .stop: RoundedRectangle(cornerRadius: 3.5, style: .continuous).frame(width: 13, height: 13)
                case .voice: Icon(.mic, size: size)
                case .tools: Icon(.plus, size: 21).foregroundStyle(OnvoColor.text)
                case .settings: Icon(.sliders, size: size)
                }
            }
            .chatSteps { BuildSteps.step($0) }
    }

    private var theme: ChatTheme {
        var theme = ChatTheme(accent: OnvoColor.accent, outgoing: OnvoColor.bubble, outgoingText: OnvoColor.text,
                              surface: OnvoColor.fill, font: OnvoFont.font(.regular, size: size), maxContentWidth: 720)
        theme.textSize = size
        theme.typeface = ChatTypeface(id: "gellix") { size, weight in
            OnvoFont.uiFont(weight == .semibold ? .semibold : .regular, size: size)
        }
        theme.activity = .timeline
        theme.roundsOutgoing = true
        theme.answersInline = true
        theme.errorTint = OnvoColor.danger
        theme.composer.layout = .card
        theme.composer.accent = OnvoColor.action
        theme.composer.foreground = OnvoColor.onAction
        theme.composer.text = OnvoColor.text
        theme.composer.muted = OnvoColor.textTertiary
        theme.textLabels = BuildWords.labels
        return theme
    }
}

/// The words of the chat, from ONVO's own texts.
@MainActor
enum BuildWords {
    static var labels: ChatTextLabels {
        var words = ChatTextLabels()
        words.copy = tr("build.chat.copy")
        words.open = tr("build.chat.open")
        words.select = tr("build.chat.select")
        words.share = tr("build.chat.share")
        words.preview = tr("build.chat.preview")
        words.more = tr("build.chat.more")
        words.fullMessage = tr("build.chat.fullMessage")
        words.message = tr("build.chat.message")
        words.done = tr("build.chat.done")
        words.reconnecting = tr("build.chat.reconnecting")
        words.reconnect = tr("build.chat.reconnect")
        words.retry = tr("timeline.retry")
        words.compacted = tr("build.chat.compacted")
        words.thinking = tr("build.chat.thinking")
        words.thought = tr("build.chat.thought")
        words.thoughtFor = tr("build.chat.thoughtFor", ["n": "{n}"])
        words.steps = tr("build.chat.steps", ["n": "{n}"])
        words.working = tr("build.chat.working")
        words.waiting = tr("build.chat.waiting")
        words.running = tr("build.chat.working")
        words.failed = tr("build.chat.stepFailed")
        words.needsAttention = tr("build.chat.stepFailed")
        words.details = tr("build.chat.details")
        words.error = tr("build.chat.error")
        words.dismiss = tr("build.chat.dismiss")
        words.send = tr("build.chat.send")
        words.stop = tr("build.chat.stop")
        words.sendAnswers = tr("build.chat.sendAnswers")
        words.approval = tr("build.chat.question")
        words.question = tr("build.chat.question")
        words.requestTitle = tr("build.chat.question")
        words.request = tr("build.chat.question")
        words.answered = tr("build.chat.answered")
        words.otherAnswer = tr("build.chat.otherAnswer")
        words.openRequest = tr("build.chat.answer")
        words.pending = tr("build.chat.waiting")
        words.closed = tr("build.chat.closed")
        words.yourAnswer = tr("build.chat.yourAnswer")
        words.feedback = tr("build.chat.feedback")
        words.feedbackOrAnswer = tr("build.chat.otherAnswer")
        words.rejectionReason = tr("build.chat.feedback")
        words.chooseMany = tr("build.chat.chooseMany")
        words.collapse = tr("build.chat.collapse")
        words.jumpToLatest = tr("build.chat.latest")
        words.tools = tr("studio.create.reference")
        words.photos = tr("build.chat.photos")
        words.files = tr("build.chat.files")
        words.camera = tr("build.chat.camera")
        words.cameraOff = tr("feed.composer.cameraOff")
        words.queued = tr("build.chat.queued")
        words.queuedCount = tr("build.chat.queuedCount", ["count": "{count}"])
        words.queueTitle = tr("build.chat.queued")
        words.queueEmpty = tr("build.chat.queueEmpty")
        words.failedInput = tr("build.chat.notSent")
        words.reviewInput = tr("build.chat.notSent")
        words.restoreInput = tr("build.chat.restore")
        words.clearDraft = tr("build.chat.clearDraft")
        words.review = tr("build.chat.answer")
        words.pendingCount = tr("build.chat.waiting")
        return words
    }
}

/// The names of symbols that the kit asks for, in the icons of ONVO.
@MainActor
private enum BuildSymbols {
    private static let known: [String: OnvoIcon] = [
        "chevron.down": .chevronDown, "chevron.up": .chevronUp, "chevron.right": .chevronRight,
        "checkmark.circle": .checkCircle, "checkmark.circle.fill": .checkCircle, "circle": .circle, "circle.dashed": .circleDashed,
        "exclamationmark.circle": .alert, "exclamationmark.triangle": .alert, "arrow.down": .arrowDown, "arrow.up": .arrowUp,
        "arrow.up.right": .arrowUpRight, "doc.on.doc": .copy, "text.cursor": .text, "square.and.arrow.up": .share,
        "pencil": .pencil, "photo": .image, "paperclip": .attach, "camera": .camera, "clock": .clock, "list.clipboard": .list,
        "checklist": .list, "checkmark.shield": .shield, "questionmark.circle": .question, "character.cursor.ibeam": .text,
        "info.circle": .info, "message": .chat, "xmark": .close, "terminal": .terminal, "brain": .sparkles, "plus": .plus,
        "waveform": .waveform, "mic": .mic,
    ]

    static func image(_ name: String) -> Image? {
        if let icon = OnvoIcon(rawValue: name) { return Image(onvo: icon) }
        return known[name].map { Image(onvo: $0, filled: name.hasSuffix(".fill")) }
    }
}

/// What the AI does, in words for somebody who does not write code.
@MainActor
enum BuildSteps {
    private static let tools: [String: (key: String, icon: OnvoIcon)] = [
        "games_guide": ("guide", .book), "games_get": ("look", .games), "games_mine": ("look", .games),
        "games_draft": ("look", .games), "games_register": ("register", .cube), "games_update": ("listing", .pencil),
        "games_upload_image": ("art", .image), "games_image_status": ("art", .image),
        "games_stage_upload": ("upload", .upload), "games_stage": ("stage", .rocket), "games_reuse_build": ("stage", .rocket),
        "games_review": ("review", .shield), "games_release_impact": ("review", .shield), "games_play_link": ("link", .link),
        "read": ("read", .document), "view": ("read", .document), "ls": ("read", .folder), "glob": ("search", .search),
        "grep": ("search", .search), "websearch": ("web", .globe), "webfetch": ("web", .globe),
        "write": ("write", .code), "edit": ("change", .code), "multiedit": ("change", .code), "apply_patch": ("change", .code),
        "todowrite": ("plan", .list), "update_plan": ("plan", .list),
    ]

    static func step(_ call: ChatToolCall) -> ChatStep {
        // "mcp__onvo__games_stage" and "Edit" both end in the name that counts.
        let name = (call.name ?? "").components(separatedBy: "__").last?.lowercased() ?? ""
        if call.isShellCommand { return shell(call.shellCommandText ?? "") }
        guard let known = tools[name] else { return ChatStep(title: tr("build.step.other"), symbol: OnvoIcon.sparkles.rawValue) }
        let hasDetail = ["read", "search", "write", "change"].contains(known.key)
        return ChatStep(title: tr("build.step." + known.key), symbol: known.icon.rawValue, detail: hasDetail ? call.stepDetail : nil)
    }

    /// A command says nothing to most people, so only its purpose is shown.
    private static func shell(_ command: String) -> ChatStep {
        let command = command.lowercased()
        func has(_ words: String...) -> Bool { words.contains { command.contains($0) } }
        if has("test", "playwright") { return ChatStep(title: tr("build.step.test"), symbol: OnvoIcon.checkDouble.rawValue) }
        if has("build", "vite", "tsc", "esbuild") { return ChatStep(title: tr("build.step.build"), symbol: OnvoIcon.hammer.rawValue) }
        if has("install") { return ChatStep(title: tr("build.step.install"), symbol: OnvoIcon.download.rawValue) }
        return ChatStep(title: tr("build.step.command"), symbol: OnvoIcon.terminal.rawValue)
    }
}
