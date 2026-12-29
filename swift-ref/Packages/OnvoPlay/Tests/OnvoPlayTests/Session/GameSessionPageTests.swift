import XCTest
@testable import OnvoPlay

/// The page's side: starting, settings, playing alone, limits and hostile messages.
final class GameSessionPageTests: XCTestCase {
    func testTheFirstViewMountsTheGameAndReadyIsHeardOnce() async {
        let bench = SessionBench(save: RawJSON(trusted: #"{"level":2}"#))
        await bench.session.setSound(false)
        await bench.session.setLook(x: -0.4, y: 1)
        await bench.session.setGraphics(["resolution": "low", "secret": true])
        await bench.session.setFocus(true)
        await bench.connect(ready: #"{"type":"ready","hasLook":true,"graphics":["resolution","fps",7,"\#(String(repeating: "x", count: 24))"]}"#)
        bench.session.receive(#"{"type":"ready","hasLook":false}"#, gesture: false)
        bench.session.receive(#"{"type":"failure"}"#, gesture: false)
        let messages = await bench.settle()
        XCTAssertEqual(bench.app.values, [.ready(hasLook: true, graphics: ["resolution", "fps"])])
        XCTAssertTrue(messages[0].hasPrefix(#"{"type":"view","payload":{"session":"id-2","roomId":null,"connection":"solo","#))
        XCTAssertTrue(messages[0].hasSuffix(#""data":{"level":2},"version":0,"online":false,"connected":true},"storageMode":"account"}"#))
        XCTAssertEqual(Array(messages.dropFirst()), [
            #"{"type":"graphics","settings":{"resolution":"low"}}"#,
            #"{"type":"sound","enabled":false}"#,
            #"{"type":"look","x":-1,"y":1}"#,
            #"{"type":"focus","active":true}"#,
        ])
        await bench.close()
    }

    func testSettingsAreToldOnceAndOnlyToARunningGame() async {
        let bench = SessionBench()
        await bench.session.setSound(true)
        await bench.connect()
        let count = await bench.settle().count
        await bench.session.setSound(true)
        await bench.session.setLook(x: 1, y: 1)
        await bench.session.setGraphics(["fps": true])
        let viewport = GameViewport(width: 390.4, height: 844, insets: .init(top: 58.2, right: 0, bottom: 34, left: -1), layout: .immersive)
        await bench.session.setViewport(viewport)
        await bench.session.setViewport(viewport)
        let messages = await bench.settle()
        XCTAssertEqual(Array(messages[count...]), [
            #"{"type":"viewport","payload":{"width":390,"height":844,"insets":{"top":59,"bottom":34,"left":0,"right":0},"layout":"immersive","fullscreen":true,"collapsed":false}}"#,
        ])
        await bench.close()
    }

    func testAGameThatFailsToStart() async {
        let bench = SessionBench()
        await bench.session.pageConnected()
        bench.session.receive(#"{"id":1,"type":"save","session":"id-2","payload":1,"version":0}"#, gesture: false)
        bench.session.receive(#"{"type":"failure"}"#, gesture: false)
        bench.session.receive(#"{"type":"ready"}"#, gesture: false)
        await bench.wait("failed") { bench.app.values == [.failed] }
        // The next page starts clean.
        await bench.connect()
        XCTAssertEqual(bench.app.values, [.failed, .ready(hasLook: false, graphics: [])])
        XCTAssertTrue(bench.solo.writes.values.isEmpty)
        await bench.close()
    }

    func testSoloSavesHaveVersions() async {
        let bench = SessionBench()
        await bench.connect()
        let before = await bench.session.hasSoloSave()
        XCTAssertFalse(before)
        let first = await bench.command(1, "save", #"{"b":1,"a":2}"#, extra: #","version":0"#)
        XCTAssertEqual(first, #"{"type":"ack","id":1}"#)
        XCTAssertEqual(bench.views.last?["data"]?.raw.text, #"{"b":1,"a":2}"#)
        XCTAssertEqual(bench.views.last?["version"], .number(1))
        // The view comes first, so the game's promise resolves with the new state in place.
        XCTAssertTrue(bench.messages.last == first && bench.messages.dropLast().last!.contains(#""type":"view""#))

        let stale = await bench.command(2, "save", "{}", extra: #","version":0"#)
        XCTAssertEqual(stale, #"{"type":"ack","id":2,"error":"stale_version"}"#)
        let missing = await bench.command(3, "save", nil, extra: #","version":1"#)
        XCTAssertEqual(missing, #"{"type":"ack","id":3,"error":"too_large"}"#)
        let limit = await bench.command(4, "save", "\"" + String(repeating: "é", count: 4095) + "\"", extra: #","version":1"#)
        XCTAssertEqual(limit, #"{"type":"ack","id":4}"#)
        let large = await bench.command(5, "save", "\"" + String(repeating: "é", count: 4096) + "\"", extra: #","version":2"#)
        XCTAssertEqual(large, #"{"type":"ack","id":5,"error":"too_large"}"#)
        let event = await bench.command(6, "event", #"{"data":1}"#)
        XCTAssertEqual(event, #"{"type":"ack","id":6,"error":"offline"}"#)
        await bench.close()
        XCTAssertEqual(bench.solo.saved.withLock { $0?.byteCount }, 8192, "the last save is written before closing")
    }

    func testASavedNullIsNoSave() async {
        for save in ["null", "0"] {
            let bench = SessionBench(save: RawJSON(trusted: "null"))
            await bench.connect()
            var hasSave = await bench.session.hasSoloSave()
            XCTAssertFalse(hasSave)
            _ = await bench.command(1, "save", save, extra: #","version":0"#)
            hasSave = await bench.session.hasSoloSave()
            XCTAssertEqual(hasSave, save == "0")
            XCTAssertEqual(bench.views.last?["version"], .number(1))
            await bench.close()
        }
    }

    func testResetKeepsTheOldPageFromSavingAgain() async {
        let bench = SessionBench(save: RawJSON(trusted: "5"))
        await bench.connect()
        let old = await bench.session.sessionID
        await bench.session.resetSoloSave()
        bench.session.receive(#"{"id":1,"type":"save","session":"\#(old)","payload":6,"version":0}"#, gesture: false)
        let answer = await bench.answer(1)
        XCTAssertEqual(answer, #"{"type":"ack","id":1,"error":"session_changed"}"#)
        let hasSave = await bench.session.hasSoloSave()
        XCTAssertFalse(hasSave)
        XCTAssertNil(bench.solo.saved.withLock { $0 })
        await bench.session.pageConnected()
        await bench.wait("fresh view") { bench.views.count == 2 }
        XCTAssertEqual(bench.views.last?["data"], .null)
        XCTAssertEqual(bench.views.last?["version"], .number(0))
        await bench.close()
    }

    func testCommandsPerSecond() async {
        let bench = SessionBench()
        await bench.connect()
        bench.time.withLock { $0 += 1000 }
        for id in 1 ... 50 { await bench.post(id, "nonsense", nil) }
        let last = await bench.answer(48), over = await bench.answer(49)
        XCTAssertEqual(last, #"{"type":"ack","id":48,"error":"invalid_command"}"#)
        XCTAssertEqual(over, #"{"type":"ack","id":49,"error":"rate_limit"}"#)
        bench.time.withLock { $0 += 1000 }
        let next = await bench.command(51, "nonsense", nil)
        XCTAssertEqual(next, #"{"type":"ack","id":51,"error":"invalid_command"}"#)
        await bench.close()
    }

    func testHostileMessagesAreHarmless() async {
        let bench = SessionBench()
        await bench.connect()
        let count = await bench.settle().count
        let deep = String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)
        for text in [
            "", "null", "7", "[]", #""ready""#, "{", "{}", "{}{}", #"{"type":7,"id":"1"}"#, #"{"type":null}"#,
            #"{"id":9007199254740992,"type":"save"}"#, #"{"id":1e999,"type":"save"}"#, #"{"id":1.5,"type":"save"}"#,
            #"{"id":-1e400}"#, #"{"id":[1]}"#, #"{"id":NaN}"#, deep, #"{"type":"positions","session":"id-2","positions":\#(deep)}"#,
            #"{"type":"signal","session":"id-2","payload":\#(deep),"to":\#(deep)}"#, #"{"type":"profile","session":"id-2","seat":{}}"#,
            #"{"type":"sync","session":{"a":1},"name":[],"payload":1}"#, "\u{0}\u{FFFF}", #"{"type":"room"}"#,
            #"{"id":7,"type":"save","pad":"\#(String(repeating: "x", count: PageInbox.maxMessageBytes))"}"#,
        ] { bench.session.receive(text, gesture: true) }
        let messages = await bench.settle()
        XCTAssertEqual(messages.count, count, "\(messages.dropFirst(count))")
        XCTAssertEqual(bench.app.values.count, 1)

        let odd: [(String, String?, String, String)] = [
            ("save", "1", #","version":"0""#, "stale_version"), ("save", "1", #","version":1e999"#, "stale_version"),
            ("save", "1", "", "stale_version"), ("storage", nil, "", "invalid_command"), ("storage", "[]", "", "invalid_command"),
            ("storage", #"{"op":7}"#, "", "invalid_command"), ("storage", #"{"op":"get","key":{}}"#, "", "validation_failed"),
        ]
        for (index, (type, payload, extra, code)) in odd.enumerated() {
            let answer = await bench.command(index + 1, type, payload, extra: extra)
            XCTAssertEqual(answer, #"{"type":"ack","id":\#(index + 1),"error":"\#(code)"}"#)
        }
        await bench.close()
    }

    func testAFloodCannotFillTheMemory() async {
        let inbox = PageInbox()
        for _ in 0 ..< 5000 { inbox.add("{}", gesture: false) }
        inbox.finish()
        var count = 0
        for await message in inbox.messages { inbox.took(message); count += 1 }
        XCTAssertEqual(count, PageInbox.maxWaiting)
    }

    func testPanelsNeedATouchAndAFocusedGame() async {
        let bench = SessionBench()
        await bench.connect()
        let session = await bench.session.sessionID
        func ask(_ type: String, gesture: Bool = true, session: String) {
            bench.session.receive(#"{"type":"\#(type)","session":"\#(session)","seat":"other"}"#, gesture: gesture)
        }
        ask("room", gesture: false, session: session)
        ask("room", session: "old")
        ask("profile", session: session)
        await bench.settle()
        await bench.session.setFocus(false)
        ask("chat", session: session)
        await bench.settle()
        XCTAssertEqual(bench.app.values.count, 1)
        await bench.session.setFocus(true)
        ask("room", session: session)
        ask("chat", session: session)
        await bench.settle()
        XCTAssertEqual(Array(bench.app.values.dropFirst()), [.panel(.room), .panel(.chat)])
        await bench.close()

        let offline = SessionBench(game: PlayGame(id: "moss", title: "Moss"))
        await offline.connect()
        offline.session.receive(#"{"type":"room","session":"id-2"}"#, gesture: true)
        await offline.settle()
        XCTAssertEqual(offline.app.values.count, 1)
        await offline.close()
    }

    func testANewPageGetsNothingOfTheOldOne() async {
        let bench = SessionBench()
        await bench.connect()
        bench.device.hold()
        let service = FakeService(hasAccount: false)
        let held = SessionBench(service: service)
        held.device.hold()
        await held.connect()
        await held.post(1, "storage", #"{"op":"list"}"#)
        await held.wait("storage call") { !held.device.calls.values.isEmpty }
        await held.session.pageLost()
        // Still on its way when the page went.
        held.session.receive(#"{"id":2,"type":"nonsense"}"#, gesture: false)
        await held.session.setSound(false)
        await held.session.pageConnected()
        held.device.release()
        held.session.receive(#"{"type":"ready"}"#, gesture: false)
        await held.wait("ready again") { held.app.values.count == 2 }
        let messages = await held.settle()
        XCTAssertFalse(messages.contains { $0.contains(#""ack""#) }, "\(messages)")
        XCTAssertEqual(messages.last, #"{"type":"sound","enabled":false}"#)
        XCTAssertEqual(held.views.count, 2)
        await held.close()
        await bench.close()
    }

    func testCloseEndsBothStreamsAndEverythingAfterIsIgnored() async {
        let bench = SessionBench()
        await bench.connect()
        await bench.close()
        let count = bench.page.values.count
        bench.session.receive(#"{"id":1,"type":"save"}"#, gesture: false)
        await bench.session.pageConnected()
        await bench.session.joinRoom("room", RoomJoinOptions())
        await bench.session.resetSoloSave()
        await bench.session.close()
        do {
            try await bench.session.perform(.end)
            XCTFail("a closed session has no room")
        } catch { XCTAssertEqual(error as? PlayError, .offline) }
        XCTAssertEqual(bench.page.values.count, count)
        XCTAssertEqual(bench.app.values.count, 1)
    }
}
