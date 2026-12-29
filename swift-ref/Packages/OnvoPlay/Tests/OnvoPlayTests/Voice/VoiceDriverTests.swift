import XCTest
@testable import OnvoPlay

@MainActor
final class VoiceDriverTests: XCTestCase {
    private let transport = FakeVoiceTransport()
    private let rotation = AsyncStream<Void>.makeStream()
    private var grants: [RoomVoiceAccess] = []
    /// What the service has now. A grant carries it.
    private var revision = 1
    private var grantError: PlayError?

    // MARK: Connecting

    func testAudioIsTakenFirstAndGivenBackLast() async {
        let driver = makeDriver()
        driver.update(.voice())
        await settle()
        XCTAssertEqual(transport.takeLog(), ["audio on", "connect 1"])
        XCTAssertEqual(driver.link, .connected)
        XCTAssertTrue(driver.isActive)

        driver.update(nil)
        XCTAssertEqual(transport.takeLog(), ["disconnect 1", "audio off"])
        XCTAssertEqual(driver.link, .off)
        XCTAssertFalse(driver.isActive)
    }

    func testAudioIsHeldWhileTheRoomReconnects() async {
        let driver = await listening()
        driver.update(.voice(status: .reconnecting))
        XCTAssertEqual(transport.takeLog(), ["disconnect 1"])
        XCTAssertEqual(driver.link, .reconnecting)
        XCTAssertTrue(driver.isActive)
    }

    func testEveryConnectionAsksForItsOwnGrant() async {
        let driver = await listening()
        moveChannel(of: driver)
        await settle()
        XCTAssertEqual(grants.map(\.revision), [1, 2])
        XCTAssertEqual(transport.takeLog(), ["disconnect 1", "connect 2"])
    }

    func testAConnectionGivenUpBeforeItStartsIsNeverMade() async {
        let driver = makeDriver()
        var hasLeft = false
        // The first news after the grant: the connection is ordered and has not started yet.
        driver.onChange = { [unowned self, unowned driver] in
            guard !grants.isEmpty, !hasLeft else { return }
            hasLeft = true
            driver.update(nil)
        }
        driver.update(.voice())
        await settle()
        XCTAssertTrue(hasLeft)
        XCTAssertEqual(transport.takeLog(), ["audio on", "disconnect 1", "audio off"])
    }

    func testFailuresReachTheScreen() async {
        grantError = PlayError("voice_unavailable")
        let driver = makeDriver()
        driver.update(.voice())
        await settle()
        XCTAssertEqual(driver.link, .failed(.access))

        grantError = nil
        transport.connectIssue = .media
        driver.retry()
        await settle()
        XCTAssertEqual(driver.link, .failed(.media))

        transport.connectIssue = nil
        driver.setOnline(true)
        await settle()
        XCTAssertEqual(driver.link, .connected)
    }

    // MARK: Microphone

    func testSpeakingAndMuting() async {
        let driver = await speaking()
        XCTAssertEqual(transport.takeLog(), ["open 2", "publish 2 on 1", "published 2"])
        XCTAssertEqual(driver.openMics, ["me"])

        driver.toggleMic()
        XCTAssertEqual(transport.takeLog(), ["close 2"], "The device closes in the same turn")
        XCTAssertEqual(driver.mic, .off)
        await settle()
        XCTAssertEqual(transport.takeLog(), ["unpublish 1"])
    }

    func testATapTakenBackAtOnceNeverTouchesTheDevice() async {
        let driver = await listening()
        driver.toggleMic()
        driver.toggleMic()
        await settle()
        XCTAssertEqual(transport.takeLog(), ["close 2"])
        XCTAssertEqual(driver.mic, .off)
    }

    func testPublicationsKeepTheOrderOfTheTaps() async {
        transport.holdPublish()
        let driver = await listening()
        driver.toggleMic()
        await settle()
        driver.toggleMic()
        driver.toggleMic()
        await settle()
        XCTAssertEqual(transport.takeLog(), ["open 2", "publish 2 on 1", "close 2", "open 3"])
        transport.releasePublish()
        await settle()
        XCTAssertEqual(transport.takeLog(), ["published 2", "unpublish 1", "publish 3 on 1", "published 3"])
        XCTAssertEqual(driver.mic, .live)
    }

    func testAPublicationThatLostItsReasonIsSkipped() async {
        transport.holdPublish()
        let driver = await listening()
        for _ in 0..<3 { driver.toggleMic(); await settle() }
        driver.toggleMic()
        transport.releasePublish()
        await settle()
        XCTAssertFalse(transport.log.contains("publish 3 on 1"))
        XCTAssertEqual(driver.mic, .off)
    }

    func testMicrophoneFailuresReachTheScreen() async {
        transport.microphoneIssue = .microphoneDenied
        let driver = await listening()
        driver.toggleMic()
        await settle()
        XCTAssertEqual(driver.micIssue, .microphoneDenied)

        transport.microphoneIssue = nil
        transport.publishFails = true
        driver.toggleMic()
        await settle()
        XCTAssertEqual(driver.micIssue, .sendFailed)
        XCTAssertEqual(driver.mic, .off)
    }

    func testARotationMovesTheOpenMicrophone() async {
        let driver = await speaking()
        _ = transport.takeLog()
        transport.onEvent?(.disconnected(connection: 1, channelDeleted: true))
        XCTAssertEqual(driver.link, .rotating)
        moveChannel(of: driver)
        await settle()
        XCTAssertEqual(transport.takeLog(), ["disconnect 1", "connect 3", "publish 2 on 3", "published 2"])
        XCTAssertEqual(driver.mic, .live)
    }

    func testARotationEndsWhenTheRoomStaysSilent() async {
        let driver = await listening()
        transport.onEvent?(.disconnected(connection: 1, channelDeleted: true))
        await settle()
        XCTAssertEqual(driver.link, .rotating)
        rotation.continuation.yield()
        await settle()
        XCTAssertEqual(driver.link, .failed(.ended))
    }

    // MARK: Others

    func testTheRosterBelongsToTheCurrentConnection() async {
        let driver = await listening()
        transport.onEvent?(.roster(connection: 1, listeners: ["ana", "bo"], openMics: ["ana"]))
        transport.onEvent?(.speaking(connection: 1, seats: ["ana"]))
        XCTAssertEqual(driver.listeners, ["me", "ana", "bo"])
        XCTAssertEqual(driver.openMics, ["ana"])
        XCTAssertEqual(driver.speaking, ["ana"])

        moveChannel(of: driver)
        XCTAssertEqual(driver.listeners, [])
        XCTAssertEqual(driver.speaking, [])
        transport.onEvent?(.roster(connection: 1, listeners: ["ana"], openMics: ["ana"]))
        XCTAssertEqual(driver.openMics, [])
    }

    func testSilenceIsLocalAndForgottenWithTheRoom() async {
        let driver = await listening()
        transport.onEvent?(.roster(connection: 1, listeners: ["ana", "bo"], openMics: []))
        driver.toggleSilence(of: "ana")
        XCTAssertEqual(transport.volumes, ["ana": 0, "bo": 1])
        moveChannel(of: driver)
        XCTAssertEqual(driver.silenced, ["ana"])
        driver.update(nil)
        XCTAssertEqual(driver.silenced, [])
    }

    func testASilencedSeatIsStillSilentWhenItReturns() async {
        let driver = await listening()
        transport.onEvent?(.roster(connection: 1, listeners: ["ana"], openMics: []))
        driver.toggleSilence(of: "ana")
        transport.onEvent?(.roster(connection: 1, listeners: [], openMics: []))
        XCTAssertEqual(transport.volumes, ["ana": 0])
        driver.toggleSilence(of: "ana")
        XCTAssertEqual(transport.volumes, [:])
    }

    func testAChosenVolumeAddsToDistanceAndSilence() async {
        let driver = await listening(.voice(range: 10))
        transport.onEvent?(.roster(connection: 1, listeners: ["ana", "bo"], openMics: []))
        driver.move(["me": [0, 0], "ana": [5, 0], "bo": [0, 0]])
        driver.setVolume(1.5, of: "ana")
        XCTAssertEqual(transport.volumes, ["ana": 0.75, "bo": 1])
        driver.setVolume(7, of: "bo")
        XCTAssertEqual(transport.volumes, ["ana": 0.75, "bo": 2])
        driver.toggleSilence(of: "ana")
        XCTAssertEqual(transport.volumes["ana"], 0)
        driver.toggleSilence(of: "ana")
        XCTAssertEqual(transport.volumes["ana"], 0.75)
        driver.setVolume(1, of: "ana")
        XCTAssertEqual(driver.volumes, ["bo": 2])
        driver.update(.voice(id: "other"))
        XCTAssertEqual(driver.volumes, [:], "Seats are new in every room")
    }

    /// The room changes its channel often, and a voice can sound before the new roster is here.
    func testAQuietSeatStaysQuietWhileTheChannelChanges() async {
        let driver = await listening()
        transport.onEvent?(.roster(connection: 1, listeners: ["ana", "bo"], openMics: []))
        driver.setVolume(0.25, of: "ana")
        moveChannel(of: driver)
        XCTAssertEqual(transport.volumes, ["ana": 0.25])
        driver.setPaused(true)
        driver.setVolume(1, of: "ana")
        XCTAssertEqual(transport.volumes, ["ana": 0], "Nobody is heard during a pause")
    }

    func testVoicesFadeWithDistanceAndOnlyChangesAreSent() async {
        let driver = await listening(.voice(range: 10))
        transport.onEvent?(.roster(connection: 1, listeners: ["ana", "bo"], openMics: []))
        driver.move(["me": [0, 0], "ana": [5, 0]])
        XCTAssertEqual(transport.volumes, ["ana": 0.5, "bo": 0])
        let updates = transport.volumeUpdates
        driver.move(["me": [0, 0], "ana": [5.001, 0]])
        driver.move(["ana": [9, 0]])
        XCTAssertEqual(transport.volumeUpdates, updates)
        driver.update(.voice())
        XCTAssertEqual(transport.volumes, ["ana": 1, "bo": 1])
    }

    // MARK: Pause, meter, device

    func testAPauseIsQuietInBothDirections() async {
        let driver = await speaking()
        transport.onEvent?(.roster(connection: 1, listeners: ["ana"], openMics: []))
        driver.setPaused(true)
        XCTAssertEqual(driver.mic, .off)
        XCTAssertEqual(driver.link, .connected)
        XCTAssertEqual(transport.volumes, ["ana": 0])
        driver.setPaused(false)
        XCTAssertEqual(transport.volumes, ["ana": 1])
        XCTAssertEqual(driver.mic, .off)

        driver.setPaused(true)
        driver.toggleMic()
        XCTAssertFalse(driver.isPaused)
    }

    func testTheMeterRunsOnlyWhileItIsSeenAndLive() async {
        let driver = await listening()
        driver.setMeterVisible(true)
        XCTAssertNil(transport.meter)
        driver.toggleMic()
        await settle()
        transport.meter?(0.14)
        XCTAssertEqual(driver.level, 1)
        transport.onEvent?(.interrupted)
        XCTAssertNil(transport.meter)
        transport.onEvent?(.resumed(after: .seconds(2), asAsked: true))
        XCTAssertNotNil(transport.meter)
        driver.setMeterVisible(false)
        XCTAssertNil(transport.meter)
        XCTAssertEqual(driver.level, 0)
    }

    func testDeviceNewsReachesTheScreen() async {
        let driver = await speaking()
        transport.onEvent?(.output("AirPods"))
        XCTAssertEqual(driver.output, "AirPods")
        transport.onEvent?(.interrupted)
        XCTAssertTrue(driver.isInterrupted)
        transport.onEvent?(.resumed(after: .seconds(90), asAsked: true))
        XCTAssertEqual(driver.micIssue, .microphoneInterrupted)
        transport.onEvent?(.reconnecting(connection: 1))
        XCTAssertEqual(driver.link, .reconnecting)
        transport.onEvent?(.reconnected(connection: 1))
        XCTAssertEqual(driver.link, .connected)
    }

    // MARK: Helpers

    private func makeDriver() -> VoiceDriver {
        let ticks = rotation.stream
        return VoiceDriver(transport: transport, access: { [unowned self] in
            if let grantError { throw grantError }
            grants.append(.grant(revision: revision))
            return grants[grants.count - 1]
        }, wait: { _ in for await _ in ticks { return } })
    }

    private func moveChannel(of driver: VoiceDriver) {
        revision += 1
        driver.update(.voice(revision: revision))
    }

    private func listening(_ room: RoomSnapshot = .voice()) async -> VoiceDriver {
        let driver = makeDriver()
        driver.update(room)
        await settle()
        _ = transport.takeLog()
        return driver
    }

    private func speaking() async -> VoiceDriver {
        let driver = await listening()
        driver.toggleMic()
        await settle()
        XCTAssertEqual(driver.mic, .live)
        return driver
    }

    /// Lets every task that can run finish its turn. Nothing here waits for real time.
    private func settle() async {
        for _ in 0..<50 { await Task.yield() }
    }
}
