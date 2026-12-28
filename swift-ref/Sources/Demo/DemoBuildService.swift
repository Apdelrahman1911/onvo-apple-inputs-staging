#if DEBUG
import Foundation
import MindwireChatCore

/// Build chats without a server: a few old ones, and an AI that plays the same script for every
/// new idea. It ends with a version of a recorded game, which can really be played.
struct DemoBuildService: BuildService {
    private static func t(_ english: String, _ arabic: String) -> String { DemoWords.say(english, arabic) }

    private static func ago(_ hours: Double) -> String { Date().addingTimeInterval(-hours * 3600).ISO8601Format() }

    func sessions() async throws -> [BuildSession] {
        // Like the server: no address for an account without the Creator plan.
        if [.free, .soon].contains(DemoMode.plan) { throw APIError(httpStatus: 404, rawCode: "not_found", message: "") }
        if DemoMode.scenario == .empty { return [] }
        return [
            BuildSession(id: "demo-reef", title: Self.t("Two divers cross a reef in the dark", "غوّاصان يعبران الشعاب في الظلام"),
                         game: "reef-relay", version: 1, agent: "claude-code", updatedAt: Self.ago(0.4)),
            BuildSession(id: "demo-surfer", title: Self.t("Skate under a red moon with friends", "تزلّج تحت قمر أحمر مع الأصدقاء"),
                         game: "dusk-surfer", version: 1, agent: "codex", updatedAt: Self.ago(5)),
            BuildSession(id: "demo-cats", title: Self.t("A heist where only one of us can see", "عملية سطو يرى فيها واحد منا فقط"), agent: "claude-code", updatedAt: Self.ago(26)),
            BuildSession(id: "demo-coastline", title: Self.t("Race across an island at sunset", "سباق عبر جزيرة عند الغروب"),
                         game: "coastline", version: 2, state: .ready, agent: "codex", updatedAt: Self.ago(74)),
            BuildSession(id: "demo-courier", title: Self.t("Run before the lights go out", "اركض قبل أن تنطفئ الأضواء"),
                         game: "rooftop-courier", version: 1, agent: "claude-code", updatedAt: Self.ago(290)),
        ]
    }

    func create(title: String, basedOn game: String?) async throws -> BuildSession {
        BuildSession(id: UUID().uuidString, title: title, state: .working, updatedAt: Date().ISO8601Format())
    }

    func rename(_ id: String, to title: String) async throws {}
    func delete(_ id: String) async throws {}
    func seen(_ id: String) async throws {}

    @MainActor
    func chat(for session: BuildSession) -> ChatSession {
        ChatSession(id: session.id, transport: DemoBuilder(game: session.game, version: session.version ?? 0),
                    messages: history(of: session))
    }

    private func history(of session: BuildSession) -> [MindwireChatCore.ChatMessage] {
        guard session.id.hasPrefix("demo-") else { return [] }
        var parts = [ChatPart(kind: .thinking, text: Self.t("One car, one island and a few big jumps are enough for a first version.",
                                                            "سيارة وجزيرة وبضع قفزات كبيرة تكفي للإصدار الأول."), durationMs: 6_000)]
        if let game = session.game, let version = session.version {
            parts.append(ChatPart(text: Self.t("I’ll build the island first, then the car and the jumps.",
                                               "سأبني الجزيرة أولًا، ثم السيارة والقفزات.")))
            parts += DemoBuilder.steps.enumerated().map { index, step in
                ChatPart(kind: .tool, durationMs: 900, tool: ChatToolCall(id: "h\(index)", name: step.name, input: .object(step.input), output: "ok"))
            }
            parts.append(ChatPart(kind: .tool, durationMs: 1_400, tool: ChatToolCall(
                id: "stage", name: "mcp__onvo__games_stage", output: DemoBuilder.staged(game, version: version))))
            parts.append(ChatPart(text: DemoBuilder.closing))
        } else {
            parts.append(ChatPart(text: Self.t("I like that. One player sees the map, the others only hear them. **Shall we start with the vault or the way out?**",
                                               "أعجبتني. لاعب يرى الخريطة، والآخرون يسمعونه فقط. **هل نبدأ بالخزنة أم بطريق الهروب؟**")))
        }
        return [MindwireChatCore.ChatMessage(id: session.id + "-1", chatId: session.id, role: .user, text: session.title, createdAt: session.updatedAt),
                MindwireChatCore.ChatMessage(id: session.id + "-2", chatId: session.id, role: .assistant, createdAt: session.updatedAt, parts: parts)]
    }
}

/// Thinks, asks one question, works through its steps and hands in a version.
private actor DemoBuilder: ChatTransport, ChatInteractionProvider {
    private var open: [String: ChatEventStream.Continuation] = [:]
    private let game: String
    private var version: Int

    init(game: String?, version: Int) {
        self.game = game ?? "coastline"
        // The recordings have two versions of Coastline and one of the others.
        self.version = game == nil ? 1 : version
    }

    struct Step { let name: String; let input: [String: ChatJSON] }

    static let steps = [
        Step(name: "mcp__onvo__games_guide", input: [:]),
        Step(name: "mcp__onvo__games_register", input: [:]),
        Step(name: "Write", input: ["file_path": .string("src/course.ts"), "content": .string("export const laps = 3;")]),
        Step(name: "Write", input: ["file_path": .string("src/car.ts"), "content": .string("export const speed = 14;")]),
        Step(name: "Write", input: ["file_path": .string("src/road.ts"), "content": .string("export const width = 6;")]),
        Step(name: "Bash", input: ["command": .string("npm run build")]),
        Step(name: "Bash", input: ["command": .string("npm test")]),
        Step(name: "mcp__onvo__games_upload_image", input: [:]),
    ]

    static var closing: String {
        DemoWords.say(
            "The first version is ready. This is in it:\n\n- **Three roads** around the island\n- **Jumps** that get bigger every lap\n- **Rooms** for you and five friends\n\nPlay it and tell me what should change.",
            "أول إصدار جاهز. هذا ما فيه:\n\n- **ثلاث طرق** حول الجزيرة\n- **قفزات** تكبر مع كل لفة\n- **غرف** لك ولخمسة أصدقاء\n\nجرّبه وأخبرني بما تريد تغييره.")
    }

    /// Like the answer of `games_stage`, with the title and the art of the recorded game.
    static func staged(_ game: String, version: Int) -> String {
        struct Draft: Decodable { let title: String; let images: [String]? }
        let draft = try? DemoServer.shared.value("/games/\(game)/draft") as Draft
        let answer: [String: Any] = ["game": game, "version": version, "title": draft?.title ?? game,
                                     "images": draft?.images ?? [], "sha256": String(repeating: "0", count: 64)]
        return (try? JSONSerialization.data(withJSONObject: answer)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    func send(_ request: ChatRequest) async throws -> ChatResponse {
        let id = request.requestId, isFirst = request.history.isEmpty
        let (stream, sink) = ChatEventStream.makeStream()
        open[id] = sink
        let work = Task {
            if isFirst { try await begin(id, sink) } else { try await finish(sink) }
        }
        sink.onTermination = { [weak self] _ in
            work.cancel()
            Task { await self?.forget(id) }
        }
        return .stream(stream)
    }

    func respond(runId: String, interactionId: String, reply: ChatInteractionReply) async throws {
        guard let sink = open[runId] else { throw ChatError.message("This question is closed.") }
        sink.yield(.init(type: .interaction, interaction: Self.question(answer: reply)))
        Task { try await finish(sink) }
    }

    private func forget(_ id: String) { open[id] = nil }

    private func begin(_ id: String, _ sink: ChatEventStream.Continuation) async throws {
        let thoughts = DemoWords.isArabic
            ? "لعبة تُفهم في ثوانٍ وتناسب جولات قصيرة مع الأصدقاء. "
            : "Easy to read in seconds, and short enough for a few rounds with friends. "
        try await say(thoughts, as: "thoughts", .thinking, sink)
        let intro = DemoWords.isArabic
            ? "فكرة رائعة. سأبدأ بنسخة صغيرة يمكنك لعبها خلال دقائق، ثم نحسّنها معًا."
            : "Love it. I’ll start with a small version you can play in minutes, and we make it better together."
        try await say(intro, as: "intro", .text, sink)
        try await Task.sleep(for: .milliseconds(400))
        sink.yield(.init(type: .interaction, interaction: Self.question(answer: nil)))
    }

    private func finish(_ sink: ChatEventStream.Continuation) async throws {
        try await Task.sleep(for: .milliseconds(600))
        let round = UUID().uuidString
        for (index, step) in Self.steps.enumerated() {
            let id = "\(round)-\(index)"
            sink.yield(.init(type: .tool_use, tool: .init(id: id, name: step.name, input: .object(step.input))))
            try await Task.sleep(for: .milliseconds(1_100))
            sink.yield(.init(type: .tool_result, tool: .init(id: id, name: step.name, output: "ok")))
        }
        let id = round + "-stage", name = "mcp__onvo__games_stage"
        sink.yield(.init(type: .tool_use, tool: .init(id: id, name: name)))
        try await Task.sleep(for: .milliseconds(1_600))
        sink.yield(.init(type: .tool_result, tool: .init(id: id, name: name, output: Self.staged(game, version: version))))
        try await say(Self.closing, as: round + "-closing", .text, sink)
        sink.finish()
    }

    private func say(_ text: String, as id: String, _ type: ChatEventType, _ sink: ChatEventStream.Continuation) async throws {
        for word in text.split(separator: " ", omittingEmptySubsequences: false) {
            try await Task.sleep(for: .milliseconds(45))
            sink.yield(.init(type: type, itemId: id, text: word + " ", delta: true))
        }
    }

    private static func question(answer: ChatInteractionReply?) -> ChatInteraction {
        let isArabic = DemoWords.isArabic
        let options = isArabic
            ? [("solo", "وحدي أولًا", "تدريب ضد الوقت"), ("friends", "مع الأصدقاء", "حتى ستة في غرفة واحدة"), ("both", "الاثنان", "ابدأ وحدك، ثم ادعُ الآخرين")]
            : [("solo", "Alone first", "Practice against the clock"), ("friends", "With friends", "Up to six in one room"), ("both", "Both", "Start alone, invite the others later")]
        return ChatInteraction(
            id: "players", kind: "choice", title: isArabic ? "كيف ستلعبها؟" : "How will you play it?",
            options: options.map { ChatInteractionOption(id: $0.0, label: $0.1, description: $0.2) },
            blocking: true, needsResponse: answer == nil, response: answer, meta: ["allowOther": .bool(true)])
    }
}
#endif
