import Foundation
import Observation

/// The AI that builds games for this account: preparing its machine and signing it in.
/// What somebody types for a sign-in goes to the server once and is not kept here.
@MainActor
@Observable
final class BuilderModel {
    enum Stage: Equatable { case loading, failed, choose, preparing, broken, ways, step, connected }

    private(set) var machine: BuildMachine?
    private(set) var signIn: BuildSignIn?
    private(set) var method: BuildSignIn.Method?
    private(set) var step: BuildSignIn.Step?
    private(set) var isWorking = false
    private(set) var problem: APIError?
    /// Somebody looks for another AI while the machine still has the last one.
    var isChoosing = false { didSet { if isChoosing != oldValue { problem = nil } } }

    @ObservationIgnored private let api: BuilderAPI
    @ObservationIgnored private let sleep: Sleep

    init(api: BuilderAPI, sleep: @escaping Sleep = Pause.real) {
        self.api = api
        self.sleep = sleep
    }

    var isConnected: Bool { machine?.connected == true }

    var stage: Stage {
        guard let machine else { return problem == nil ? .loading : .failed }
        if isChoosing { return .choose }
        switch machine.state {
        case .missing: return .choose
        case .preparing: return .preparing
        case .failed: return .broken
        case .ready:
            if machine.connected { return .connected }
            if step != nil { return .step }
            if signIn != nil { return .ways }
            return problem == nil ? .loading : .failed
        }
    }

    /// The fields to fill in now. The first step of a key has none of its own.
    var fields: [BuildSignIn.Field] {
        guard let step, step.status == .needsInput else { return [] }
        return step.fields ?? method?.fields ?? []
    }

    /// What most people use, and everything there is.
    var usualMethods: [BuildSignIn.Method] {
        let all = signIn?.methods ?? []
        let usual = all.filter { $0.interactive || $0.id == "apiKey" }
        return usual.isEmpty ? all : usual
    }

    /// What was typed, ready to send. Nil while something is missing.
    func answers(_ typed: [String: String]) -> [String: String]? {
        var answers: [String: String] = [:]
        for field in fields {
            // A list shows its first choice, so that one counts until another is chosen.
            let value = (typed[field.key] ?? field.options?.first?.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { answers[field.key] = value } else if field.required == true { return nil }
        }
        return answers.isEmpty ? nil : answers
    }

    // MARK: Reading

    /// Only which AI builds. It lets the machine sleep.
    func look() async {
        guard let machine = try? await api.machine(), !isWorking, !Task.isCancelled else { return }
        take(machine)
    }

    /// Everything that the page needs.
    func load() async {
        if machine == nil || signIn == nil { problem = nil }
        do {
            let machine = try await api.machine()
            guard !isWorking, !Task.isCancelled else { return }
            take(machine)
            guard machine.state == .ready, !machine.connected, signIn == nil else { return }
            let signIn = try await api.signIn()
            guard !isWorking, !Task.isCancelled, self.machine?.agent == machine.agent else { return }
            // Asking the machine can bring out that it was signed in all along.
            if signIn.connected { take(try await api.machine()) } else { self.signIn = signIn }
        } catch {
            // What is on the screen stays there when a later look fails.
            if stage == .loading, !Task.isCancelled { problem = APIError.shown(error) }
        }
    }

    /// Runs as long as the page is open and in front. Coming back from the provider asks right away.
    func watch() async {
        await load()
        while !Task.isCancelled {
            if !isWorking {
                if stage == .preparing || stage == .loading { await load() }
                if stage == .step, step?.status == .pending { await ask() }
            }
            guard (try? await sleep(.seconds(3))) != nil else { return }
        }
    }

    /// For another account.
    func clear() {
        forgetSignIn()
        machine = nil
        isChoosing = false
        problem = nil
    }

    private func take(_ next: BuildMachine) {
        if next.agent != machine?.agent || next.state != .ready || next.connected { forgetSignIn() }
        machine = next
    }

    private func forgetSignIn() {
        signIn = nil
        method = nil
        step = nil
    }

    /// The provider tells the machine, not this phone.
    private func ask() async {
        let flow = step?.flow
        do {
            let next = try await api.step(flow)
            guard !isWorking, step?.status == .pending, step?.flow == flow else { return }
            await go(to: next)
        } catch {
            guard let error = APIError.shown(error), step?.flow == flow, (400..<500).contains(error.httpStatus),
                  error.httpStatus != 429 else { return }
            back()
            problem = error
        }
    }

    // MARK: Doing

    func prepare(_ agent: String) async {
        await work {
            take(try await api.prepare(agent))
            isChoosing = false
        }
    }

    func begin(_ method: BuildSignIn.Method) async {
        await work {
            let next = try await api.begin(method.id)
            self.method = method
            step = nil
            await go(to: next)
        }
    }

    /// False keeps what was typed, so that it can be corrected.
    func submit(_ values: [String: String]) async -> Bool {
        await work { await go(to: try await api.step(step?.flow, values: values)) }
    }

    /// Leaves the way that was chosen. The machine drops an unfinished sign-in by itself.
    func back() {
        method = nil
        step = nil
        problem = nil
    }

    func signOut() async {
        await work {
            try await api.signOut()
            machine = try await api.machine()
        }
        await load()
    }

    /// True when the machine is gone, and its chats with it.
    func remove() async -> Bool {
        await work {
            try await api.removeMachine()
            forgetSignIn()
            machine = try await api.machine()
        }
    }

    private func go(to next: BuildSignIn.Step) async {
        step = next.after(step)
        guard next.status == .complete else { return }
        if let machine = try? await api.machine() { take(machine) }
        // The next look finds out how it went.
        if !isConnected { back(); signIn = nil }
    }

    @discardableResult
    private func work(_ action: () async throws -> Void) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            try await action()
            return true
        } catch {
            problem = APIError.shown(error)
            return false
        }
    }
}
