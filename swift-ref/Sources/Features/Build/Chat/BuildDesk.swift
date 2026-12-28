import Foundation
import MindwireChatCore
import Observation
import UIKit

/// The build chats of one login: the list, and the ones that are open or still at work.
@MainActor @Observable
final class BuildDesk {
    /// Whether the server builds games for this account. It says no without the Creator plan.
    enum Access { case unknown, off, on }

    private(set) var access = Access.unknown
    private(set) var sessions: [BuildSession] = []
    private(set) var isLoading = false
    private(set) var problem: APIError?
    @ObservationIgnored let account: String?
    @ObservationIgnored private let service: any BuildService
    @ObservationIgnored private var visible: String?
    @ObservationIgnored private var loading: Task<Void, Never>?
    private var chats: [String: ChatSession] = [:]

    init(service: any BuildService, account: String?) {
        self.service = service
        self.account = account
    }

    var isOn: Bool { access == .on }

    /// For the tab bar: chats at work, chats that wait for an answer, and versions nobody opened yet.
    var badge: Int { sessions.count { var session = $0; session.state = state(of: $0); return session.needsAttention } }

    // MARK: List

    /// - Parameter again: asks also after the server has said no.
    func load(again: Bool = false) async {
        if let loading { return await loading.value }
        guard account != nil, again || access != .off else { return }
        // On its own, so that it goes on for whoever else waits when a page closes.
        let task = Task { await fetch() }
        loading = task
        await task.value
        loading = nil
    }

    private func fetch() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let found = try await service.sessions()
            sessions = found.sorted { $0.updatedAt > $1.updatedAt }
            access = .on
            problem = nil
        } catch {
            guard let error = APIError.shown(error) else { return }
            if [404, 405].contains(error.httpStatus) {
                access = .off
                problem = nil
            } else { problem = error }
        }
    }

    func session(_ id: String) -> BuildSession? { sessions.first { $0.id == id } }

    /// What an open chat knows is newer than the list.
    func state(of session: BuildSession) -> BuildSession.State {
        guard let chat = chats[session.id] else { return session.state }
        if !chat.pendingPrompts.isEmpty { return .waiting }
        if chat.isRunning || chat.isSubmitting { return .working }
        if chat.isLoading { return session.state }
        return [.working, .waiting].contains(session.state) ? .idle : session.state
    }

    func rename(_ id: String, to title: String) async throws {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        try await service.rename(id, to: title)
        change(id) { $0.title = title }
    }

    func delete(_ id: String) async throws {
        try await service.delete(id)
        chats.removeValue(forKey: id)?.detach()
        sessions.removeAll { $0.id == id }
    }

    private func change(_ id: String, _ edit: (inout BuildSession) -> Void) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        edit(&sessions[index])
    }

    // MARK: Chats

    /// The same object as long as this login lasts, so work goes on while other pages are open.
    func chat(for session: BuildSession) -> ChatSession {
        if let known = chats[session.id] { return known }
        let chat = service.chat(for: session), id = session.id
        chat.onEvent = { [weak self] event in self?.heard(event, in: id) }
        chats[id] = chat
        return chat
    }

    /// Makes a chat and sends the idea as its first message.
    func start(_ idea: String, picture: UIImage?, basedOn reference: GamePlan.Reference?) async throws -> BuildSession {
        let session = try await service.create(title: BuildSession.title(from: idea), basedOn: reference?.id)
        sessions.insert(session, at: 0)
        var text = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        if let reference { text += "\n\n" + tr("build.chat.reference", ["game": "\(reference.title ?? reference.id) (\(reference.id))"]) }
        let files = picture?.jpegData(compressionQuality: 0.82).map {
            [ChatAttachment(name: "idea.jpg", mime: "image/jpeg", data: $0)]
        } ?? []
        let chat = chat(for: session)
        // Knows the history first. Sending into a chat that is still loading does nothing.
        await chat.connect()
        if !chat.send(text, attachments: files) {
            chat.draft = text
            chat.attachments = files
        }
        return session
    }

    func opened(_ id: String) {
        visible = id
        if session(id)?.state == .ready { markSeen(id) }
    }

    func closed(_ id: String) {
        if visible == id { visible = nil }
        // One that works is followed on, for the badge. The others read again when they are opened.
        guard let chat = chats[id], !chat.isRunning, chat.draft.isEmpty, chat.transport is ChatRunTransport else { return }
        chat.detach()
        chats[id] = nil
    }

    private func markSeen(_ id: String) {
        change(id) { $0.state = .idle }
        Task { try? await service.seen(id) }
    }

    /// The tool that hands in a version answers with the game and its number.
    private func heard(_ event: ChatEvent, in id: String) {
        let now = Date().ISO8601Format()
        switch event.type {
        case .tool_result:
            guard let staged = StagedVersion(event.tool?.output) else { return }
            change(id) {
                $0.game = staged.game
                $0.version = staged.version
                $0.updatedAt = now
                if visible != id { $0.state = .ready }
            }
        case .result, .error:
            change(id) { $0.updatedAt = now }
        default: break
        }
    }

    func end() {
        chats.values.forEach { $0.detach() }
        chats = [:]
        sessions = []
    }
}

/// What `games_stage` answers: a version that can be played in private.
struct StagedVersion: Decodable, Hashable {
    let game: String
    let version: Int
    let title: String
    let sha256: String
    var images: [String]?

    /// Nil for the answer of any other tool.
    init?(_ output: String?) {
        guard let output, output.first == "{",
              let value = try? JSONDecoder().decode(Self.self, from: Data(output.utf8)) else { return nil }
        self = value
    }
}
