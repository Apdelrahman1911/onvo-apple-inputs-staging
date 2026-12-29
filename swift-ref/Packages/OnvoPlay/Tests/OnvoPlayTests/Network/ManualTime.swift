import Foundation
import XCTest
@testable import OnvoPlay

/// A clock that only moves when a test says so, with a fixed die.
final class ManualTime: PlayTime {
    private struct Sleeper {
        let end: Duration
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Duration.seconds(1000)
        var sleepers: [UUID: Sleeper] = [:]
        var dice = 0.0
    }

    private let state = Locked(State())

    func now() -> Duration { state.withLock { $0.now } }
    func random() -> Double { state.withLock { $0.dice } }
    func setDice(_ value: Double) { state.withLock { $0.dice = value } }

    func sleep(for duration: Duration) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                state.withLock { state in
                    if Task.isCancelled { return continuation.resume(throwing: CancellationError()) }
                    state.sleepers[id] = Sleeper(end: state.now + duration, continuation: continuation)
                }
            }
        } onCancel: {
            state.withLock { $0.sleepers.removeValue(forKey: id) }?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Duration) {
        let due = state.withLock { state in
            state.now += duration
            let due = state.sleepers.filter { $0.value.end <= state.now }
            due.keys.forEach { state.sleepers.removeValue(forKey: $0) }
            return due.values.sorted { $0.end < $1.end }
        }
        due.forEach { $0.continuation.resume() }
    }

    /// What is left of every running timer, shortest first.
    var timers: [Duration] {
        state.withLock { state in state.sleepers.values.map { $0.end - state.now }.sorted() }
    }

    /// Waits until a timer of exactly this length is running and lets it end.
    func fire(_ duration: Duration, file: StaticString = #filePath, line: UInt = #line) async {
        await eventually("a timer of \(duration), running: \(timers)", file: file, line: line) { timers.contains(duration) }
        advance(by: duration)
    }
}

/// Waits for tasks on other threads. The time limit only matters when a test fails.
func eventually(_ message: @autoclosure () -> String = "condition", file: StaticString = #filePath, line: UInt = #line,
                _ condition: () async -> Bool) async {
    let end = ContinuousClock.now + .seconds(30)
    while ContinuousClock.now < end {
        if await condition() { return }
        await Task.yield()
        try? await Task.sleep(for: .microseconds(200))
    }
    XCTFail("Timed out waiting for " + message(), file: file, line: line)
}

/// Gives every task that could do something wrong the chance to do it.
func settle() async {
    for _ in 0..<20 { await Task.yield() }
    try? await Task.sleep(for: .milliseconds(5))
}

func assertThrows(_ expected: PlayError, file: StaticString = #filePath, line: UInt = #line,
                  _ operation: () async throws -> some Any) async {
    do {
        _ = try await operation()
        XCTFail("Expected \(expected.code)", file: file, line: line)
    } catch {
        XCTAssertEqual(error as? PlayError, expected, file: file, line: line)
    }
}

func assertCode(_ expected: String, file: StaticString = #filePath, line: UInt = #line,
                _ operation: () async throws -> some Any) async {
    do {
        _ = try await operation()
        XCTFail("Expected \(expected)", file: file, line: line)
    } catch {
        XCTAssertEqual((error as? PlayError)?.code, expected, file: file, line: line)
    }
}
