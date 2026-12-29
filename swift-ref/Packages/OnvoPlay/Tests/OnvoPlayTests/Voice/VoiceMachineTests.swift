import XCTest
@testable import OnvoPlay

final class VoiceMachineTests: XCTestCase {
    private var machine = VoiceMachine()

    // MARK: Listening

    func testNothingHappensWithoutVoice() {
        for room in [nil, .voice(isOn: false), .voice(channel: nil), .voice(status: .closed)] as [RoomSnapshot?] {
            XCTAssertEqual(follow(room), [])
            XCTAssertEqual(machine.link, .off)
            XCTAssertFalse(machine.needsAudio)
            XCTAssertEqual(machine.handle(.toggleMic), [])
            XCTAssertEqual(machine.mic, .off)
        }
    }

    func testListeningConnectsByItselfWithTheMicrophoneOff() {
        XCTAssertEqual(follow(.voice()), [.requestAccess(connection: 1)])
        XCTAssertEqual(machine.link, .connecting)
        XCTAssertTrue(machine.needsAudio)
        XCTAssertEqual(machine.handle(.granted(connection: 1, .grant())), [.connect(connection: 1, url: "wss://voice.test", token: "token")])
        XCTAssertEqual(machine.handle(.connected(connection: 1)), [])
        XCTAssertEqual(machine.link, .connected)
        XCTAssertEqual(machine.mic, .off)
    }

    func testRosterChangesDoNotReconnect() {
        listen()
        XCTAssertEqual(follow(.voice()), [])
        XCTAssertEqual(machine.link, .connected)
    }

    func testAGrantForAnotherRevisionIsRefused() {
        _ = follow(.voice(revision: 2))
        XCTAssertEqual(machine.handle(.granted(connection: 1, .grant(revision: 1))), [.disconnect(connection: 1)])
        XCTAssertEqual(machine.link, .failed(.access))
        XCTAssertEqual(follow(.voice(revision: 3)), [.requestAccess(connection: 2)])
    }

    func testAnswersForAnOlderConnectionAreIgnored() {
        _ = follow(.voice(revision: 1))
        XCTAssertEqual(follow(.voice(revision: 2)), [.disconnect(connection: 1), .requestAccess(connection: 2)])
        XCTAssertEqual(machine.handle(.granted(connection: 1, .grant())), [])
        for late in [.connected(connection: 1), .connectFailed(connection: 1, .media), .reconnecting(connection: 1),
                     .disconnected(connection: 1, channelDeleted: true), .rotationExpired(connection: 1)] as [VoiceMachine.Event] {
            XCTAssertEqual(machine.handle(late), [])
            XCTAssertEqual(machine.link, .connecting)
        }
    }

    // MARK: Failure and retry

    func testEveryStageOfAFailureHasItsReason() {
        for issue in [.access, .signal, .media] as [VoiceIssue] {
            machine = VoiceMachine()
            _ = follow(.voice())
            XCTAssertEqual(machine.handle(.connectFailed(connection: 1, issue)), [.disconnect(connection: 1)])
            XCTAssertEqual(machine.link, .failed(issue))
            XCTAssertFalse(machine.needsAudio)
        }
    }

    func testAnEndedSessionFails() {
        listen()
        XCTAssertEqual(machine.handle(.disconnected(connection: 1, channelDeleted: false)), [.disconnect(connection: 1)])
        XCTAssertEqual(machine.link, .failed(.ended))
    }

    func testAFailureStaysThroughRosterChangesUntilATap() {
        failToConnect()
        XCTAssertEqual(follow(.voice()), [])
        XCTAssertEqual(machine.link, .failed(.signal))
        XCTAssertEqual(machine.handle(.retry), [.requestAccess(connection: 2)])
        XCTAssertEqual(machine.link, .connecting)
        XCTAssertEqual(machine.handle(.retry), [])
    }

    func testOfflineKeepsTheAudioAndReconnectsWithTheNetwork() {
        listen()
        XCTAssertEqual(machine.handle(.online(false)), [])
        XCTAssertEqual(machine.link, .connected)
        _ = machine.handle(.disconnected(connection: 1, channelDeleted: false))
        XCTAssertEqual(machine.link, .failed(.offline))
        XCTAssertTrue(machine.needsAudio)
        XCTAssertEqual(machine.handle(.online(true)), [.requestAccess(connection: 2)])
    }

    func testTheReturnOfTheNetworkOnlyRestoresListening() {
        speak()
        _ = machine.handle(.online(false))
        XCTAssertEqual(machine.handle(.disconnected(connection: 1, channelDeleted: false)),
                       [.closeMicrophone(capture: 2), .unpublish(connection: 1), .disconnect(connection: 1)])
        _ = machine.handle(.online(true))
        _ = machine.handle(.granted(connection: 3, .grant()))
        XCTAssertEqual(machine.handle(.connected(connection: 3)), [])
        XCTAssertEqual(machine.mic, .off)
    }

    func testOneTapAfterAFailureReconnectsAndSpeaks() {
        failToConnect()
        XCTAssertEqual(machine.handle(.toggleMic), [.requestAccess(connection: 3)])
        XCTAssertEqual(machine.mic, .opening)
        _ = machine.handle(.granted(connection: 3, .grant()))
        XCTAssertEqual(machine.handle(.connected(connection: 3)), [.openMicrophone(capture: 2)])
    }

    func testRepairKeepsTheConnectionAndTheMicrophone() {
        speak()
        XCTAssertEqual(machine.handle(.reconnecting(connection: 1)), [])
        XCTAssertEqual(machine.link, .reconnecting)
        XCTAssertEqual(machine.mic, .opening)
        XCTAssertEqual(machine.handle(.connected(connection: 1)), [])
        XCTAssertEqual(machine.mic, .live)
    }

    func testARepairReportedAfterTheEndChangesNothing() {
        listen()
        _ = machine.handle(.disconnected(connection: 1, channelDeleted: true))
        _ = machine.handle(.connected(connection: 1))
        XCTAssertEqual(machine.link, .rotating)
        _ = machine.handle(.rotationExpired(connection: 1))
        _ = machine.handle(.connected(connection: 1))
        XCTAssertEqual(machine.link, .failed(.ended))
    }

    // MARK: Microphone

    func testATapOpensPublishesAndGoesLive() {
        listen()
        XCTAssertEqual(machine.handle(.toggleMic), [.openMicrophone(capture: 2)])
        XCTAssertEqual(machine.mic, .opening)
        XCTAssertEqual(machine.handle(.captured(capture: 2)), [.publish(connection: 1, capture: 2, bitrate: 64_000)])
        XCTAssertTrue(machine.mayPublish(connection: 1, capture: 2))
        XCTAssertEqual(machine.handle(.published(connection: 1, capture: 2)), [])
        XCTAssertEqual(machine.mic, .live)
    }

    func testMutingClosesTheDeviceBeforeAnythingElse() {
        speak()
        XCTAssertEqual(machine.handle(.toggleMic), [.closeMicrophone(capture: 2), .unpublish(connection: 1)])
        XCTAssertEqual(machine.mic, .off)
        XCTAssertFalse(machine.mayPublish(connection: 1, capture: 2))
    }

    func testATapWhileConnectingWaitsForTheConnection() {
        _ = follow(.voice())
        XCTAssertEqual(machine.handle(.toggleMic), [])
        XCTAssertEqual(machine.mic, .opening)
        _ = machine.handle(.granted(connection: 1, .grant()))
        XCTAssertEqual(machine.handle(.connected(connection: 1)), [.openMicrophone(capture: 2)])
        XCTAssertEqual(follow(.voice()), [])
    }

    func testAPermissionThatComesAfterCancellingStaysClosed() {
        listen()
        _ = machine.handle(.toggleMic)
        XCTAssertEqual(machine.handle(.toggleMic), [.closeMicrophone(capture: 2)])
        XCTAssertEqual(machine.handle(.captured(capture: 2)), [.closeMicrophone(capture: 2)])
        XCTAssertEqual(machine.handle(.captureFailed(capture: 2, .microphoneDenied)), [])
        XCTAssertNil(machine.micIssue)
        XCTAssertEqual(machine.mic, .off)
    }

    func testMicrophoneFailuresAreShownUntilTheNextTap() {
        for issue in [.microphoneDenied, .microphoneMissing, .microphoneBusy, .microphoneFailed] as [VoiceIssue] {
            machine = VoiceMachine()
            listen()
            _ = machine.handle(.toggleMic)
            XCTAssertEqual(machine.handle(.captureFailed(capture: 2, issue)), [.closeMicrophone(capture: 2)])
            XCTAssertEqual(machine.micIssue, issue)
            XCTAssertEqual(machine.mic, .off)
            XCTAssertEqual(machine.link, .connected)
            _ = machine.handle(.toggleMic)
            XCTAssertNil(machine.micIssue)
        }
    }

    func testAFailedPublicationReleasesTheMicrophone() {
        listen()
        _ = machine.handle(.toggleMic)
        _ = machine.handle(.captured(capture: 2))
        XCTAssertEqual(machine.handle(.publishFailed(connection: 1, capture: 2)), [.closeMicrophone(capture: 2), .unpublish(connection: 1)])
        XCTAssertEqual(machine.micIssue, .sendFailed)
        XCTAssertEqual(machine.handle(.published(connection: 1, capture: 2)), [])
        XCTAssertEqual(machine.mic, .off)
    }

    func testAGrantWithoutPublishingOnlyListens() {
        listen(.grant(publish: false))
        XCTAssertEqual(machine.handle(.toggleMic), [.closeMicrophone(capture: 2)])
        XCTAssertEqual(machine.micIssue, .listenOnly)
    }

    func testBitrateOutsideTheAgreedRangeFallsBack() {
        for (granted, used) in [(nil, 40_000), (15_999, 40_000), (16_000, 16_000), (128_000, 128_000), (128_001, 40_000)] as [(Int?, Int)] {
            machine = VoiceMachine()
            listen(.grant(bitrate: granted))
            _ = machine.handle(.toggleMic)
            XCTAssertEqual(machine.handle(.captured(capture: 2)), [.publish(connection: 1, capture: 2, bitrate: used)])
        }
    }

    func testClosingFromOutsideNeverOpens() {
        speak()
        XCTAssertEqual(machine.handle(.closeMic), [.closeMicrophone(capture: 2), .unpublish(connection: 1)])
        XCTAssertEqual(machine.handle(.closeMic), [])
        XCTAssertEqual(machine.mic, .off)
    }

    // MARK: Rotation

    func testTheSameCaptureSurvivesARotation() {
        speak()
        XCTAssertEqual(machine.handle(.disconnected(connection: 1, channelDeleted: true)), [.startRotationTimer(connection: 1)])
        XCTAssertEqual(machine.link, .rotating)
        XCTAssertEqual(machine.mic, .opening)
        XCTAssertEqual(machine.handle(.publishFailed(connection: 1, capture: 2)), [])

        XCTAssertEqual(follow(.voice(revision: 2)), [.disconnect(connection: 1), .requestAccess(connection: 3)])
        _ = machine.handle(.granted(connection: 3, .grant(revision: 2)))
        XCTAssertEqual(machine.handle(.connected(connection: 3)), [.publish(connection: 3, capture: 2, bitrate: 64_000)])
        XCTAssertEqual(machine.handle(.rotationExpired(connection: 1)), [])
        _ = machine.handle(.published(connection: 3, capture: 2))
        XCTAssertEqual(machine.mic, .live)
    }

    func testARevisionThatArrivesBeforeTheDeletionKeepsTheCaptureToo() {
        speak()
        XCTAssertEqual(follow(.voice(revision: 2)), [.disconnect(connection: 1), .requestAccess(connection: 3)])
        XCTAssertEqual(machine.mic, .opening)
    }

    func testARotationWithoutANewChannelEnds() {
        speak()
        _ = machine.handle(.disconnected(connection: 1, channelDeleted: true))
        XCTAssertEqual(machine.handle(.disconnected(connection: 1, channelDeleted: false)), [])
        XCTAssertEqual(machine.handle(.rotationExpired(connection: 1)), [.closeMicrophone(capture: 2), .disconnect(connection: 1)])
        XCTAssertEqual(machine.link, .failed(.ended))
    }

    func testAChannelDeletedWhileConnectingIsAFailure() {
        _ = follow(.voice())
        _ = machine.handle(.disconnected(connection: 1, channelDeleted: true))
        XCTAssertEqual(machine.link, .failed(.ended))
    }

    // MARK: Losing the right to speak

    func testEveryLossOfTheRightToSpeakReleasesAtOnce() {
        let losses: [RoomSnapshot?] = [
            .voice(canSpeak: false),
            .voice(channel: .group, scope: "red"),
            .voice(status: .reconnecting),
            .voice(status: .closed),
            .voice(isOn: false),
            .voice(channel: nil),
            .voice(selfID: "me-again"),
            .voice(id: "other"),
            nil,
        ]
        for room in losses {
            machine = VoiceMachine()
            speak()
            XCTAssertEqual(follow(room).prefix(2), [.closeMicrophone(capture: 2), .unpublish(connection: 1)])
            XCTAssertNotEqual(machine.mic, .live)
        }
    }

    func testGettingTheRightBackDoesNotReopenTheMicrophone() {
        speak()
        _ = follow(.voice(canSpeak: false))
        XCTAssertFalse(machine.canSpeak)
        XCTAssertEqual(machine.link, .connected)
        XCTAssertEqual(follow(.voice()), [])
        XCTAssertTrue(machine.canSpeak)
        XCTAssertEqual(machine.mic, .off)
    }

    func testAnotherScopeOfTheSameGroupIsAnotherChannel() {
        _ = follow(.voice(channel: .group, scope: "red-1"))
        _ = machine.handle(.granted(connection: 1, .grant()))
        _ = machine.handle(.connected(connection: 1))
        _ = machine.handle(.toggleMic)
        XCTAssertEqual(follow(.voice(channel: .group, scope: "red-2")), [.closeMicrophone(capture: 2)])
    }

    func testVoiceFollowsTheRoomSocket() {
        listen()
        XCTAssertEqual(follow(.voice(status: .reconnecting)), [.disconnect(connection: 1)])
        XCTAssertEqual(machine.link, .reconnecting)
        XCTAssertTrue(machine.needsAudio)
        XCTAssertEqual(follow(.voice()), [.requestAccess(connection: 2)])
        XCTAssertEqual(follow(nil), [.disconnect(connection: 2)])
        XCTAssertFalse(machine.needsAudio)
    }

    // MARK: A microphone that comes back with the room

    /// From Wi-Fi to cellular with the phone in a pocket.
    func testAMicrophoneThatWasOnOpensAgainWithTheRoom() {
        speak()
        XCTAssertEqual(follow(.voice(status: .reconnecting)),
                       [.closeMicrophone(capture: 2), .unpublish(connection: 1), .disconnect(connection: 1), .startWishTimer(wish: 3)])
        XCTAssertEqual(machine.mic, .opening)
        XCTAssertEqual(follow(.voice(status: .reconnecting)), [])
        XCTAssertEqual(follow(.voice()), [.requestAccess(connection: 4)])
        _ = machine.handle(.granted(connection: 4, .grant()))
        XCTAssertEqual(machine.handle(.connected(connection: 4)), [.openMicrophone(capture: 5)])
        XCTAssertEqual(machine.handle(.wishExpired(wish: 3)), [], "It is over with the room's return")
        XCTAssertEqual(machine.mic, .opening)
    }

    func testAMicrophoneThatWaitsTooLongStaysOff() {
        speak()
        _ = follow(.voice(status: .reconnecting))
        XCTAssertEqual(machine.handle(.wishExpired(wish: 3)), [])
        XCTAssertEqual(machine.mic, .off)
        XCTAssertEqual(machine.micIssue, .microphoneInterrupted)
        _ = follow(.voice())
        _ = machine.handle(.granted(connection: 4, .grant()))
        XCTAssertEqual(machine.handle(.connected(connection: 4)), [])
    }

    func testAWaitingMicrophoneIsGivenUp() {
        let ends: [(String, (inout VoiceMachine) -> Void)] = [
            ("a tap", { _ = $0.handle(.toggleMic) }),
            ("a pause", { _ = $0.handle(.closeMic) }),
            ("a call", { _ = $0.handle(.interrupted) }),
            ("no right to speak", { _ = $0.handle(.seat(VoiceSeat(.voice(canSpeak: false)))) }),
            ("another channel", { _ = $0.handle(.seat(VoiceSeat(.voice(channel: .group, scope: "red")))) }),
            ("another room", { _ = $0.handle(.seat(VoiceSeat(.voice(id: "other")))) }),
            ("the end of the room", { _ = $0.handle(.seat(nil)) }),
        ]
        for (name, end) in ends {
            machine = VoiceMachine()
            speak()
            _ = follow(.voice(status: .reconnecting))
            end(&machine)
            XCTAssertEqual(machine.mic, .off, name)
        }
    }

    // MARK: Interruptions

    func testAShortInterruptionKeepsTheMicrophone() {
        speak()
        _ = machine.handle(.interrupted)
        XCTAssertTrue(machine.isInterrupted)
        XCTAssertEqual(machine.handle(.resumed(after: .seconds(30), asAsked: true)), [])
        XCTAssertFalse(machine.isInterrupted)
        XCTAssertEqual(machine.mic, .live)
    }

    func testALongOrFinalInterruptionTurnsTheMicrophoneOff() {
        for (pause, asAsked) in [(31, true), (1, false)] {
            machine = VoiceMachine()
            speak()
            _ = machine.handle(.interrupted)
            XCTAssertEqual(machine.handle(.resumed(after: .seconds(pause), asAsked: asAsked)),
                           [.closeMicrophone(capture: 2), .unpublish(connection: 1)])
            XCTAssertEqual(machine.micIssue, .microphoneInterrupted)
            XCTAssertEqual(machine.link, .connected)
        }
    }

    func testListenersAreNotToldAboutTheMicrophoneAfterACall() {
        listen()
        _ = machine.handle(.interrupted)
        XCTAssertEqual(machine.handle(.resumed(after: .seconds(600), asAsked: false)), [])
        XCTAssertNil(machine.micIssue)
        XCTAssertEqual(machine.handle(.microphoneLost(.microphoneMissing)), [])
        XCTAssertNil(machine.micIssue)
    }

    func testAnInterruptionLastsThroughARoomReconnect() {
        listen()
        _ = machine.handle(.interrupted)
        _ = follow(.voice(status: .reconnecting))
        XCTAssertTrue(machine.isInterrupted)
        _ = follow(nil)
        XCTAssertFalse(machine.isInterrupted)
    }

    func testAnInterruptionEndsWithTheAudio() {
        listen()
        _ = machine.handle(.interrupted)
        _ = machine.handle(.disconnected(connection: 1, channelDeleted: false))
        XCTAssertFalse(machine.needsAudio)
        XCTAssertFalse(machine.isInterrupted, "Nobody would report its end any more")
    }

    func testALostDeviceReleasesTheMicrophone() {
        speak()
        XCTAssertEqual(machine.handle(.microphoneLost(.microphoneMissing)), [.closeMicrophone(capture: 2), .unpublish(connection: 1)])
        XCTAssertEqual(machine.micIssue, .microphoneMissing)
    }

    // MARK: Helpers

    // MARK: Another game

    func testACallGoesOnIntoTheNextGame() {
        speak()
        XCTAssertEqual(machine.handle(.moving), [.startMoveTimer(move: 3)])
        XCTAssertEqual(machine.link, .connected)
        XCTAssertEqual(machine.mic, .live)
        XCTAssertTrue(machine.needsAudio)
        XCTAssertEqual(follow(.voice(generation: 1)), [])
        XCTAssertEqual(machine.mic, .live)
        // The time is over, but the room is here.
        XCTAssertEqual(machine.handle(.moveExpired(move: 3)), [])
        XCTAssertEqual(machine.link, .connected)
        XCTAssertEqual(follow(.voice(generation: 1)), [])
    }

    func testMutingWorksBetweenTwoGamesAndSpeakingWaits() {
        speak()
        _ = machine.handle(.moving)
        XCTAssertEqual(machine.handle(.toggleMic), [.closeMicrophone(capture: 2), .unpublish(connection: 1)])
        XCTAssertEqual(machine.handle(.toggleMic), [])
        XCTAssertEqual(machine.mic, .off)
        XCTAssertEqual(follow(.voice(generation: 1)), [])
        XCTAssertEqual(machine.handle(.toggleMic), [.openMicrophone(capture: 4)])
    }

    func testACallEndsWhenItsRoomDoesNotCome() {
        speak()
        _ = machine.handle(.moving)
        XCTAssertEqual(machine.handle(.moveExpired(move: 3)), [.closeMicrophone(capture: 2), .unpublish(connection: 1), .disconnect(connection: 1)])
        XCTAssertFalse(machine.needsAudio)
        // It comes late. Listening starts again, speaking takes a tap.
        XCTAssertEqual(follow(.voice(generation: 1)), [.requestAccess(connection: 4)])
        XCTAssertEqual(machine.mic, .off)
    }

    func testAnythingElseThatChangedEndsTheOldCall() {
        for next in [.voice(revision: 2, generation: 1), .voice(channel: .group, scope: "a", generation: 1), .voice(canSpeak: false, generation: 1),
                     .voice(generation: 2), .voice(generation: 1, media: "other"), .voice(selfID: "you", generation: 1)] as [RoomSnapshot] {
            machine = VoiceMachine()
            speak()
            _ = machine.handle(.moving)
            XCTAssertEqual(follow(next), [.closeMicrophone(capture: 2), .unpublish(connection: 1), .disconnect(connection: 1), .requestAccess(connection: 4)])
            XCTAssertEqual(machine.mic, .off)
        }
    }

    func testOnlyACallThatIsUpOutlastsItsRoom() {
        _ = follow(.voice())
        XCTAssertEqual(machine.handle(.moving), [.disconnect(connection: 1)])
        XCTAssertFalse(machine.needsAudio)

        machine = VoiceMachine()
        listen()
        // Asked for, but not heard by anybody yet.
        _ = machine.handle(.toggleMic)
        XCTAssertEqual(machine.handle(.moving), [.closeMicrophone(capture: 2), .startMoveTimer(move: 3)])
        XCTAssertEqual(machine.link, .connected)
    }

    func testACallThatFailedOnTheWayStartsAgain() {
        listen()
        _ = machine.handle(.moving)
        _ = machine.handle(.disconnected(connection: 1, channelDeleted: false))
        XCTAssertEqual(follow(.voice(generation: 1)), [.requestAccess(connection: 3)])
    }

    private func follow(_ room: RoomSnapshot?) -> [VoiceMachine.Effect] { machine.handle(.seat(VoiceSeat(room))) }

    /// Connected as connection 1.
    private func listen(_ access: RoomVoiceAccess = .grant()) {
        _ = follow(.voice())
        _ = machine.handle(.granted(connection: 1, access))
        _ = machine.handle(.connected(connection: 1))
    }

    /// Connected as connection 1, live with capture 2.
    private func speak() {
        listen()
        _ = machine.handle(.toggleMic)
        _ = machine.handle(.captured(capture: 2))
        _ = machine.handle(.published(connection: 1, capture: 2))
    }

    private func failToConnect() {
        _ = follow(.voice())
        _ = machine.handle(.connectFailed(connection: 1, .signal))
    }
}
