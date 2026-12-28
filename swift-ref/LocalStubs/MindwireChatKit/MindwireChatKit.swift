import Foundation
@_exported import MindwireChatCore
import SwiftUI
import UIKit

// Compile-only local shim for the private MindwireChatKit package so untouched
// ONVO apps/ios@9137ea4a builds cleanly on ubuntu-24.04 for visual parity testing.

public enum ChatMode: Sendable { case assistant, standard }

public struct ChatFeatures: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let attachments = ChatFeatures(rawValue: 1 << 0)
    public static let camera = ChatFeatures(rawValue: 1 << 1)
    public static let thinking = ChatFeatures(rawValue: 1 << 2)
}

public enum ChatComposerIcon: Sendable { case send, stop, voice, tools, settings }

public struct ChatTypeface {
    public var id: String
    public var make: (CGFloat, Font.Weight) -> UIFont
    public init(id: String, make: @escaping (CGFloat, Font.Weight) -> UIFont) {
        self.id = id
        self.make = make
    }
}

public enum ChatActivityStyle: Sendable { case timeline, compact }
public enum ChatComposerLayout: Sendable { case card, bar }

public struct ChatComposerTheme {
    public var layout: ChatComposerLayout = .card
    public var accent: Color = .accentColor
    public var foreground: Color = .primary
    public var text: Color = .primary
    public var muted: Color = .secondary
    public init() {}
}

public struct ChatTextLabels {
    public var copy = "", open = "", select = "", share = "", preview = "", more = ""
    public var fullMessage = "", message = "", done = "", reconnecting = "", reconnect = ""
    public var retry = "", compacted = "", thinking = "", thought = "", thoughtFor = ""
    public var steps = "", working = "", waiting = "", running = "", failed = ""
    public var needsAttention = "", details = "", error = "", dismiss = "", send = ""
    public var stop = "", sendAnswers = "", approval = "", question = "", requestTitle = ""
    public var request = "", answered = "", otherAnswer = "", openRequest = "", pending = ""
    public var closed = "", yourAnswer = "", feedback = "", feedbackOrAnswer = ""
    public var rejectionReason = "", chooseMany = "", collapse = "", jumpToLatest = ""
    public var tools = "", photos = "", files = "", camera = "", cameraOff = ""
    public var queued = "", queuedCount = "", queueTitle = "", queueEmpty = ""
    public var failedInput = "", reviewInput = "", restoreInput = "", clearDraft = ""
    public var review = "", pendingCount = ""
    public init() {}
}

public struct ChatTheme {
    public var accent: Color
    public var outgoing: Color
    public var outgoingText: Color
    public var surface: Color
    public var font: Font
    public var maxContentWidth: CGFloat
    public var textSize: CGFloat = 16
    public var typeface: ChatTypeface?
    public var activity: ChatActivityStyle = .timeline
    public var roundsOutgoing: Bool = true
    public var answersInline: Bool = true
    public var errorTint: Color = .red
    public var composer: ChatComposerTheme = ChatComposerTheme()
    public var textLabels: ChatTextLabels = ChatTextLabels()

    public init(
        accent: Color,
        outgoing: Color,
        outgoingText: Color,
        surface: Color,
        font: Font,
        maxContentWidth: CGFloat = 720
    ) {
        self.accent = accent
        self.outgoing = outgoing
        self.outgoingText = outgoingText
        self.surface = surface
        self.font = font
        self.maxContentWidth = maxContentWidth
    }
}

public struct ChatStep: Sendable {
    public var title: String
    public var symbol: String
    public var detail: String?

    public init(title: String, symbol: String, detail: String? = nil) {
        self.title = title
        self.symbol = symbol
        self.detail = detail
    }
}

public struct ChatAgent {
    public var name: String
    public var avatar: Image
    public var greeting: String
    public var suggestions: [String]
    public var placeholder: String

    public init(name: String, avatar: Image, greeting: String, suggestions: [String] = [], placeholder: String = "") {
        self.name = name
        self.avatar = avatar
        self.greeting = greeting
        self.suggestions = suggestions
        self.placeholder = placeholder
    }
}

public struct ChatToolContext {
    public var call: ChatToolCall
    public var isRunning: Bool
    public init(call: ChatToolCall, isRunning: Bool = false) {
        self.call = call
        self.isRunning = isRunning
    }
}

public enum ChatLink {
    case web(URL)
}

public struct ChatShimmerText: View {
    public let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View { Text(text) }
}

public struct ChatView: View {
    public let session: ChatSession
    public let agent: ChatAgent
    public let manageConnection: Bool

    public init(session: ChatSession, agent: ChatAgent, manageConnection: Bool = true) {
        self.session = session
        self.agent = agent
        self.manageConnection = manageConnection
    }

    public var body: some View {
        VStack(spacing: 12) {
            Text(agent.greeting).font(.title2)
            Text(agent.placeholder).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

public extension View {
    func chatMode(_ mode: ChatMode) -> some View { self }
    func chatFeatures(_ features: ChatFeatures) -> some View { self }
    func chatTheme(_ theme: ChatTheme) -> some View { self }
    func chatSymbols(_ resolve: @escaping (String) -> Image?) -> some View { self }
    func chatComposerIcon<V: View>(@ViewBuilder _ content: @escaping (ChatComposerIcon, CGFloat) -> V) -> some View { self }
    func chatSteps(_ resolve: @escaping (ChatToolCall) -> ChatStep) -> some View { self }
    func toolRenderer<V: View>(_ name: String, @ViewBuilder _ content: @escaping (ChatToolContext) -> V) -> some View { self }
    func chatFollowUps(_ items: [String]) -> some View { self }
    func onChatLink(_ action: @escaping (ChatLink) -> Void) -> some View { self }
}
