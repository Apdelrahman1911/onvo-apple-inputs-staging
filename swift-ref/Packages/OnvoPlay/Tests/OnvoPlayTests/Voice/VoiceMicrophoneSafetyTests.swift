import XCTest
@testable import OnvoPlay

/// The worst thing voice can do is to listen when the player thinks it does not. Long random
/// histories, with answers that come late, twice or in the wrong order, must never get there.
final class VoiceMicrophoneSafetyTests: XCTestCase {
    func testTheDeviceIsNeverOpenWithoutAReason() {
        for seed in 1...300 {
            var world = World(seed: UInt64(seed))
            for step in 0..<200 {
                let event = world.step()
                XCTAssertNil(world.violation, "seed \(seed), step \(step), after \(event)")
                if world.violation != nil { return }
            }
            world.leave()
            XCTAssertTrue(world.open.isEmpty, "seed \(seed)")
        }
    }
}

/// A device and a service that do what the machine says and answer whenever they like.
private struct World {
    private(set) var open: Set<Int> = []

    private var machine = VoiceMachine()
    private var random: SeededNumbers
    private var room: RoomSnapshot?
    private var connections: Set<Int> = []
    private var opening: Set<Int> = []
    private var wish = 0
    /// The change of the game that runs now.
    private var move: Int?
    private var published: [(connection: Int, capture: Int)] = []

    init(seed: UInt64) { random = SeededNumbers(state: seed) }

    var violation: String? {
        if machine.mic == .off, !open.isEmpty { return "open while the screen shows off" }
        if !open.isEmpty, room?.status != .connected || room?.audience.canSpeak != true { return "open without the right to speak" }
        if open.count > 1 { return "two captures" }
        return nil
    }

    mutating func leave() { send(.seat(nil)) }

    mutating func step() -> VoiceMachine.Event {
        let event = nextEvent()
        // The device opens first and tells about it afterwards.
        if case .captured(let id) = event, opening.remove(id) != nil { open.insert(id) }
        send(event)
        return event
    }

    private mutating func send(_ event: VoiceMachine.Event) {
        let effects = machine.handle(event)
        switch event {
        case .seat: move = nil
        case .moving:
            // Without a call to keep, the room is gone at once.
            if !effects.contains(where: { if case .startMoveTimer = $0 { true } else { false } }) { room = nil }
        case .moveExpired(let id):
            if id == move { (room, move) = (nil, nil) }
        default: break
        }
        for effect in effects {
            switch effect {
            case .requestAccess(let id): connections.insert(id)
            case .openMicrophone(let id): opening.insert(id)
            case .closeMicrophone(let id): open.remove(id)
            case .publish(let connection, let capture, _): published.append((connection, capture))
            case .startWishTimer(let id): wish = id
            case .startMoveTimer(let id): move = id
            case .connect, .disconnect, .startRotationTimer, .unpublish: break
            }
        }
    }

    private mutating func nextEvent() -> VoiceMachine.Event {
        let connection = connections.randomElement(using: &random) ?? 0
        switch Int.random(in: 0..<24, using: &random) {
        case 0, 1: return changeRoom()
        case 2, 3, 4: return .toggleMic
        case 5: return .retry
        case 6: return .online(Bool.random(using: &random))
        case 7, 8: return .granted(connection: connection, .grant(revision: room?.voiceRevision ?? 1, publish: Int.random(in: 0..<8, using: &random) > 0))
        case 9, 10: return .connected(connection: connection)
        case 11: return .connectFailed(connection: connection, .signal)
        case 12: return .reconnecting(connection: connection)
        case 13: return .disconnected(connection: connection, channelDeleted: Bool.random(using: &random))
        case 14: return .rotationExpired(connection: connection)
        case 15, 16: return opening.randomElement(using: &random).map { .captured(capture: $0) } ?? .closeMic
        case 17:
            guard let sent = published.randomElement(using: &random) else { return .interrupted }
            return Bool.random(using: &random) ? .published(connection: sent.connection, capture: sent.capture)
                : .publishFailed(connection: sent.connection, capture: sent.capture)
        case 18: return .interrupted
        case 19: return .wishExpired(wish: wish)
        case 20, 21: return .moving
        case 22: return .moveExpired(move: move ?? wish)
        default: return .resumed(after: .seconds(Int.random(in: 0..<60, using: &random)), asAsked: Bool.random(using: &random))
        }
    }

    private mutating func changeRoom() -> VoiceMachine.Event {
        // Mostly an ordinary room, or nothing else would have time to happen.
        let isOrdinary = Int.random(in: 0..<3, using: &random) > 0
        room = isOrdinary
            ? .voice(revision: Int.random(in: 1...2, using: &random), generation: Int.random(in: 0...2, using: &random))
            : [nil, .voice(canSpeak: false), .voice(status: .reconnecting), .voice(status: .closed), .voice(isOn: false),
               .voice(revision: 3, channel: .group, scope: "red"), .voice(id: "other")].randomElement(using: &random)!
        return .seat(VoiceSeat(room))
    }
}

/// The same numbers in every run.
private struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
