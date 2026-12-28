import Foundation

/// The state of resuming a lost seat.
struct Recovery {
    static let delays: [Double] = [150, 400, 900, 1800, 2500, 3200, 3500]
    /// Early attempts keep this distance, however often the network changes.
    static let spacing = Duration.seconds(1)
    /// A healthy path answers a ping well within this.
    static let probeLimit = Duration.seconds(2)
    /// A pause that ends this late was stretched by the device sleeping.
    static let oversleep = Duration.seconds(5)

    var task: Task<Void, Never>?
    /// The pause before the next attempt. Cancelling it ends the pause.
    var pause: Task<Void, Never>?
    var lastAttempt: Duration?
    /// Failed attempts since the loss, or since something changed for the better.
    var failures = 0
    /// Somebody asked to try at once.
    var isUrgent = false
    var isProbing = false

    func cancel() {
        task?.cancel()
        pause?.cancel()
    }
}

extension RoomConnection {
    // MARK: Resuming

    func startRecovery(immediately: Bool) {
        recovery.lastAttempt = nil
        recovery.failures = 0
        recovery.isUrgent = immediately
        recovery.task = Task { await recover() }
    }

    private func recover() async {
        let deadline = time.now() + recoveryWindow
        var attempt = 0
        while recovery.failures < Recovery.delays.count || time.now() < deadline {
            await pause(beforeAttempt: attempt)
            guard !isStopped else { return }
            recovery.lastAttempt = time.now()
            attempt += 1
            recovery.failures += 1
            do {
                let ticket = try await service.resume()
                guard !isStopped else { return }
                url = try PlayEndpoint.socket(ticket.socketUrl, instead: url)
                let seat = try await handshake.take(ticket, at: url, within: .seconds(5))
                guard !isStopped else { return seat.socket.close(code: 1000, reason: "") }
                recovery.isUrgent = false
                adopt(seat, renewAfter: ticket.renewAfterMs)
                change { $0.status = .connected }
                return
            } catch {
                guard !isStopped else { return }
                if let refusal = error as? PlayError, Self.isFinal(refusal) { return finish(refusal.code) }
            }
        }
        finish("reconnect_failed")
    }

    /// A room can take a moment to move to another server, so failures of the service and
    /// of the network are tried again. A refusal, such as a ban, is an answer.
    static func isFinal(_ error: PlayError) -> Bool {
        if let status = error.status, status == 408 || status == 429 || (500..<600).contains(status) { return false }
        return !["offline", "connection_lost", "timeout", "worker_unavailable", "checkpoint_unavailable", "service_unavailable"].contains(error.code)
    }

    private func pause(beforeAttempt attempt: Int) async {
        let isListed = attempt < Recovery.delays.count
        let delay = isListed ? Recovery.delays[attempt] : 3000
        let planned = time.now() + .milliseconds(Int(delay + time.random() * (isListed ? 100 : 1000)))
        if !recovery.isUrgent { await sleep(until: planned) }
        // The window can be over after a sleep, but the network needs a moment to come back.
        if time.now() > planned + Recovery.oversleep { recovery.failures = 0 }
        guard recovery.isUrgent, !isStopped else { return }
        if let last = recovery.lastAttempt {
            // Not registered as a pause, so another call cannot shorten it.
            let left = min(planned, last + Recovery.spacing) - time.now()
            if left > .zero { try? await time.sleep(for: left) }
        }
        recovery.isUrgent = false
    }

    private func sleep(until moment: Duration) async {
        let left = moment - time.now()
        guard left > .zero else { return }
        let pause = Task { [time] in _ = try? await time.sleep(for: left) }
        recovery.pause = pause
        await pause.value
        recovery.pause = nil
    }

    // MARK: Waking up

    /// The network path changed or the app came back. A live connection is only checked. A
    /// dead one is resumed at once, without waiting for the system to notice it.
    func reconnectNow() async {
        guard !isStopped else { return }
        guard let socket, room.status == .connected else { return hurry() }
        guard !recovery.isProbing else { return }
        recovery.isProbing = true
        let isAlive = await answersPing(socket)
        recovery.isProbing = false
        guard !isStopped, !isAlive else { return }
        if self.socket === socket {
            connectionLost(resumeNow: true)
        } else if room.status == .reconnecting {
            hurry()
        }
    }

    /// Whatever changed deserves a full set of attempts, also at the end of the window.
    private func hurry() {
        recovery.failures = 0
        recovery.isUrgent = true
        recovery.pause?.cancel()
    }

    private func answersPing(_ socket: any PlaySocket) async -> Bool {
        let answer = OneShot<Bool>()
        let limit = Task { [time] in
            if (try? await time.sleep(for: Recovery.probeLimit)) != nil { answer.resolve(false) }
        }
        socket.ping { answer.resolve($0) }
        defer { limit.cancel() }
        return await answer.wait()
    }

    // MARK: Renewal

    /// The service gives a grant for a limited time and says when to extend it.
    func scheduleRenewal(after milliseconds: Double?) {
        renewal?.cancel()
        guard let delay = Duration(milliseconds: milliseconds), delay != .zero, !isStopped else { return }
        renewal = after(max(.seconds(1), delay)) { await $0.renew() }
    }

    private func renew() async {
        guard let current = socket else { return }
        do {
            let next = try await service.renew()
            if socket === current { scheduleRenewal(after: next) }
        } catch {
            guard socket === current else { return }
            if let refusal = error as? PlayError, [401, 403, 404, 409].contains(refusal.status) { return finish(refusal.code) }
            scheduleRenewal(after: 10_000 + time.random() * 3000)
        }
    }
}
