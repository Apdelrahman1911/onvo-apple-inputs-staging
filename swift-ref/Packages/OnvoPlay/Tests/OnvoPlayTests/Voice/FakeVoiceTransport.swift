@testable import OnvoPlay

/// Records what voice asks for. Answers come at once unless a call is held.
@MainActor
final class FakeVoiceTransport: VoiceTransport {
    var onEvent: ((VoiceTransportEvent) -> Void)?
    private(set) var log: [String] = []
    private(set) var volumes: [String: Double] = [:]
    private(set) var volumeUpdates = 0
    private(set) var meter: ((Double) -> Void)?

    var connectIssue: VoiceIssue?
    var microphoneIssue: VoiceIssue?
    var publishFails = false
    private var isPublishHeld = false
    private var heldPublish: CheckedContinuation<Void, Never>?

    func takeLog() -> [String] {
        defer { log = [] }
        return log
    }

    func holdPublish() { isPublishHeld = true }
    func releasePublish() {
        isPublishHeld = false
        heldPublish?.resume()
        heldPublish = nil
    }

    func startAudio() { log.append("audio on") }
    func stopAudio() { log.append("audio off") }

    func connect(_ connection: Int, url: String, token: String) async throws {
        log.append("connect \(connection)")
        if let connectIssue { throw connectIssue }
    }
    func disconnect(_ connection: Int) { log.append("disconnect \(connection)") }

    func openMicrophone(_ capture: Int) async throws {
        log.append("open \(capture)")
        if let microphoneIssue { throw microphoneIssue }
    }
    func closeMicrophone(_ capture: Int) { log.append("close \(capture)") }

    func publish(_ capture: Int, on connection: Int, bitrate: Int) async throws {
        log.append("publish \(capture) on \(connection)")
        if isPublishHeld { await withCheckedContinuation { heldPublish = $0 } }
        if publishFails { throw PlayError.timeout }
        log.append("published \(capture)")
    }
    func unpublish(from connection: Int) async { log.append("unpublish \(connection)") }

    func setVolumes(_ volumes: [String: Double]) {
        self.volumes = volumes
        volumeUpdates += 1
    }
    func setMeter(_ report: ((Double) -> Void)?) { meter = report }
}
