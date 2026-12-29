import Foundation
@testable import OnvoPlay

/// Answers requests from a script, by the last part of their path.
final class ScriptedTransport: PlayTransport {
    indirect enum Answer: Sendable {
        case status(Int, String, setCookie: String? = nil)
        case error(PlayError)
        /// Stays open until the request is cancelled.
        case never
        /// Follows once the test resolves it.
        case held(OneShot<Void>, Answer)

        static func data(_ json: String, _ status: Int = 200) -> Answer { .status(status, "{\"data\":" + json + "}") }
        static func refusal(_ status: Int, _ code: String, _ details: String = "null") -> Answer {
            .status(status, "{\"error\":{\"code\":\"\(code)\",\"message\":\"\",\"details\":\(details)}}")
        }
    }

    private struct State {
        var requests: [HTTPRequest] = []
        var answers: [String: [Answer]] = [:]
    }

    private let state = Locked(State())

    /// The last answer of a path repeats.
    func on(_ path: String, _ answers: Answer...) {
        state.withLock { $0.answers[path] = answers }
    }

    var requests: [HTTPRequest] { state.withLock { $0.requests } }
    var paths: [String] { requests.map { $0.url.path.replacingOccurrences(of: "/v3/play/test/", with: "") } }

    func requests(to path: String) -> [HTTPRequest] { requests.filter { $0.url.path.hasSuffix("/" + path) } }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        guard !Task.isCancelled else { throw PlayError.cancelled }
        var answer = state.withLock { state -> Answer in
            state.requests.append(request)
            let path = request.url.lastPathComponent
            guard var answers = state.answers[path], let next = answers.first else { return .refusal(404, "unscripted") }
            if answers.count > 1 { answers.removeFirst() }
            state.answers[path] = answers
            return next
        }
        if case .held(let release, let next) = answer {
            await release.wait()
            answer = next
        }
        switch answer {
        case .status(let status, let body, let cookie): return HTTPResponse(status: status, body: body, setCookie: cookie)
        case .error(let error): throw error
        case .never:
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(1)) }
            throw PlayError.cancelled
        case .held: preconditionFailure("One hold is enough")
        }
    }
}
