import Foundation
import Observation

// Compile-only local shim for the private MindwireChatCore package so untouched
// ONVO apps/ios@9137ea4a builds cleanly on ubuntu-24.04 for visual parity testing.

public enum ChatJSON: Sendable, Hashable, Codable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: ChatJSON])
    case array([ChatJSON])
    case null
}

public enum ChatRole: String, Sendable, Hashable, Codable {
    case user
    case assistant
    case system
}

public enum ChatPartKind: String, Sendable, Hashable, Codable {
    case text
    case thinking
    case tool
}

public struct ChatToolCall: Sendable, Hashable, Codable {
    public var id: String
    public var name: String?
    public var input: ChatJSON?
    public var output: String?
    public var isError: Bool?

    public init(id: String, name: String? = nil, input: ChatJSON? = nil, output: String? = nil, isError: Bool? = nil) {
        self.id = id
        self.name = name
        self.input = input
        self.output = output
        self.isError = isError
    }

    public var isShellCommand: Bool {
        let lower = (name ?? "").lowercased()
        return lower == "bash" || lower == "shell" || lower == "sh"
    }

    public var shellCommandText: String? {
        if case .object(let map) = input, case .string(let cmd) = map["command"] { return cmd }
        return nil
    }

    public var stepDetail: String? {
        if case .object(let map) = input {
            for key in ["file_path", "path", "pattern", "command"] {
                if case .string(let val) = map[key] { return val }
            }
        }
        return nil
    }
}

public struct ChatPart: Sendable, Hashable, Codable {
    public var kind: ChatPartKind
    public var text: String?
    public var durationMs: Int?
    public var tool: ChatToolCall?

    public init(kind: ChatPartKind = .text, text: String? = nil, durationMs: Int? = nil, tool: ChatToolCall? = nil) {
        self.kind = kind
        self.text = text
        self.durationMs = durationMs
        self.tool = tool
    }
}

public struct ChatMessage: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var chatId: String
    public var role: ChatRole
    public var text: String?
    public var createdAt: String
    public var parts: [ChatPart]

    public init(id: String, chatId: String, role: ChatRole, text: String? = nil, createdAt: String = "", parts: [ChatPart] = []) {
        self.id = id
        self.chatId = chatId
        self.role = role
        self.text = text
        self.createdAt = createdAt
        self.parts = parts
    }
}

public struct ChatAttachment: Sendable, Hashable {
    public var name: String
    public var mime: String
    public var data: Data

    public init(name: String, mime: String, data: Data) {
        self.name = name
        self.mime = mime
        self.data = data
    }
}

public struct ChatInteractionOption: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String
    public var description: String?

    public init(id: String, label: String, description: String? = nil) {
        self.id = id
        self.label = label
        self.description = description
    }
}

public struct ChatInteractionReply: Sendable, Hashable {
    public var options: [String]
    public var text: String

    public init(options: [String] = [], text: String = "") {
        self.options = options
        self.text = text
    }
}

public struct ChatInteraction: Sendable, Hashable, Identifiable {
    public var id: String
    public var kind: String
    public var title: String
    public var options: [ChatInteractionOption]
    public var blocking: Bool
    public var needsResponse: Bool
    public var response: ChatInteractionReply?
    public var meta: [String: ChatJSON]

    public init(
        id: String,
        kind: String,
        title: String,
        options: [ChatInteractionOption] = [],
        blocking: Bool = false,
        needsResponse: Bool = true,
        response: ChatInteractionReply? = nil,
        meta: [String: ChatJSON] = [:]
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.options = options
        self.blocking = blocking
        self.needsResponse = needsResponse
        self.response = response
        self.meta = meta
    }
}

public enum ChatEventType: String, Sendable, Hashable {
    case text
    case thinking
    case tool_use
    case tool_result
    case interaction
    case result
    case error
}

public struct ChatEvent: Sendable {
    public var type: ChatEventType
    public var itemId: String?
    public var text: String?
    public var delta: Bool
    public var tool: ChatToolCall?
    public var interaction: ChatInteraction?

    public init(
        type: ChatEventType,
        itemId: String? = nil,
        text: String? = nil,
        delta: Bool = false,
        tool: ChatToolCall? = nil,
        interaction: ChatInteraction? = nil
    ) {
        self.type = type
        self.itemId = itemId
        self.text = text
        self.delta = delta
        self.tool = tool
        self.interaction = interaction
    }
}

public typealias ChatEventStream = AsyncThrowingStream<ChatEvent, Error>

public enum ChatError: Error, Sendable {
    case message(String)
}

public struct ChatRequest: Sendable {
    public var requestId: String
    public var text: String
    public var history: [ChatMessage]

    public init(requestId: String = UUID().uuidString, text: String = "", history: [ChatMessage] = []) {
        self.requestId = requestId
        self.text = text
        self.history = history
    }
}

public enum ChatResponse: Sendable {
    case stream(ChatEventStream)
}

public protocol ChatTransport: Sendable {
    func send(_ request: ChatRequest) async throws -> ChatResponse
}

public protocol ChatRunTransport: ChatTransport {}

public protocol ChatInteractionProvider: Sendable {
    func respond(runId: String, interactionId: String, reply: ChatInteractionReply) async throws
}

public struct MindwireTransport: ChatRunTransport, Sendable {
    public let baseURL: URL
    public let agent: String

    public init(
        baseURL: URL,
        agent: String,
        session: URLSession = .shared,
        bearer: @escaping @Sendable (Bool) async throws -> String?
    ) {
        self.baseURL = baseURL
        self.agent = agent
    }

    public func send(_ request: ChatRequest) async throws -> ChatResponse {
        let (stream, cont) = ChatEventStream.makeStream()
        cont.finish()
        return .stream(stream)
    }
}

@MainActor
@Observable
public final class ChatSession {
    public let id: String
    public let transport: any ChatTransport
    public var messages: [ChatMessage]
    public var draft: String = ""
    public var attachments: [ChatAttachment] = []
    public var pendingPrompts: [ChatInteraction] = []
    public var isRunning: Bool = false
    public var isSubmitting: Bool = false
    public var isLoading: Bool = false
    public var needsReconnect: Bool = false
    public var error: String? = nil
    public var onEvent: ((ChatEvent) -> Void)?

    public init(id: String, transport: any ChatTransport, messages: [ChatMessage] = []) {
        self.id = id
        self.transport = transport
        self.messages = messages
    }

    public func connect() async {}
    public func detach() {}

    @discardableResult
    public func send(_ text: String, attachments: [ChatAttachment] = []) -> Bool {
        self.draft = ""
        self.attachments = []
        return true
    }

    public func respond(to interaction: ChatInteraction, with reply: ChatInteractionReply) async {}
}
