import XCTest
@testable import OnvoPlay

final class PlayEndpointTests: XCTestCase {
    private func endpoint(_ api: String, game: String = "test") throws -> PlayEndpoint {
        try PlayEndpoint(api: URL(string: api)!, game: game)
    }

    func testBuildsAddresses() throws {
        let remote = try endpoint("https://api.test.invalid/v3//")
        XCTAssertEqual(try remote.play("rooms").absoluteString, "https://api.test.invalid/v3/play/test/rooms")
        XCTAssertEqual(try remote.shared("/key").absoluteString, "https://api.test.invalid/v3/games/test/shared/key")
        XCTAssertEqual(remote.socket.absoluteString, "wss://api.test.invalid/v3/play/socket")
        for host in ["127.0.0.1", "localhost", "[::1]"] {
            XCTAssertEqual(try endpoint("http://\(host):8080/v3").socket.absoluteString, "ws://\(host):8080/v3/play/socket")
        }
    }

    func testRefusesUnsafeAddresses() {
        for api in ["http://api.test.invalid/v3", "ftp://127.0.0.1/v3", "https://user@test.invalid/v3", "https://user:pass@test.invalid/v3",
                    "https://test.invalid/v3?a=1", "https://test.invalid/v3#a", "/v3"] {
            XCTAssertThrowsError(try endpoint(api), api) { XCTAssertEqual($0 as? PlayError, PlayError("invalid_endpoint")) }
        }
    }

    func testChecksTheGameID() {
        for game in ["", "Test", "a/b", "a.b", "é", String(repeating: "a", count: 65)] {
            XCTAssertThrowsError(try endpoint("https://test.invalid/v3", game: game), game) { XCTAssertEqual($0 as? PlayError, PlayError("invalid_game")) }
        }
        XCTAssertNoThrow(try endpoint("https://test.invalid/v3", game: "link_0-9"))
    }

    func testOnlyASafeSocketAddressReplacesTheDefault() throws {
        let secure = URL(string: "wss://test.invalid/v3/play/socket")!
        let local = URL(string: "ws://127.0.0.1:1/v3/play/socket")!
        XCTAssertEqual(try PlayEndpoint.socket(nil, instead: secure), secure)
        XCTAssertEqual(try PlayEndpoint.socket("wss://edge.invalid:444/v3/play/socket", instead: secure).host, "edge.invalid")
        XCTAssertEqual(try PlayEndpoint.socket("ws://127.0.0.1:2/v3/play/socket", instead: local).port, 2)
        let refused = [
            ("ws://127.0.0.1:2/v3/play/socket", secure), ("ws://localhost:2/v3/play/socket", local), ("ws://edge.invalid/v3/play/socket", local),
            ("https://edge.invalid/v3/play/socket", secure), ("wss://edge.invalid/v3/play/other", secure), ("wss://edge.invalid/v3/play/socket?a=1", secure),
            ("wss://edge.invalid/v3/play/socket#a", secure), ("wss://a@edge.invalid/v3/play/socket", secure), ("/v3/play/socket", secure), ("not a url", secure),
        ]
        for (address, current) in refused {
            XCTAssertThrowsError(try PlayEndpoint.socket(address, instead: current), address) { XCTAssertEqual($0 as? PlayError, PlayError("invalid_endpoint")) }
        }
    }
}
