import Foundation

/// Calls to the play service and what its answers mean.
struct PlayAPI: Sendable {
    let endpoint: PlayEndpoint
    let transport: any PlayTransport

    /// Sends one request, once, and returns the `data` of the answer as it was written.
    /// - Parameter guest: shows the service who the guest is, for a request that asks for a guest grant.
    func call(_ url: URL, method: String? = nil, body: RawJSON? = nil, grant: String? = nil,
              guest: GuestPass? = nil) async throws -> RawJSON {
        var headers = ["Accept": "application/json"]
        if let grant { headers["Authorization"] = "Bearer " + grant }
        if body != nil { headers["Content-Type"] = "application/json" }
        let request = HTTPRequest(url: url, method: method ?? (body == nil ? "GET" : "POST"), headers: headers, body: body?.text)
        guard let guest else { return try Self.data(of: try await transport.send(request)) }
        let response = try await guest.present { [transport] cookie in
            var request = request
            request.headers["Cookie"] = cookie
            let response = try await transport.send(request)
            return (response, response.setCookie)
        }
        return try Self.data(of: response)
    }

    func play(_ path: String, method: String? = nil, body: RawJSON? = nil, grant: String) async throws -> RawJSON {
        try await call(endpoint.play(path), method: method, body: body, grant: grant)
    }

    private static func data(of response: HTTPResponse) throws -> RawJSON {
        let isSuccess = (200..<300).contains(response.status)
        guard isSuccess || response.status >= 400 else { throw PlayError.serviceUnavailable }
        // Something on the way can answer with an HTML page, even with status 200. The
        // outcome of the request is unknown then, so it is never sent again from here.
        guard let answer = try? JSONSlices(response.body) else {
            throw PlayError("service_unavailable", status: isSuccess ? nil : response.status)
        }
        if isSuccess {
            guard let data = answer["data"] else { throw PlayError.serviceUnavailable }
            return data
        }
        throw refusal(answer.value("error"), status: response.status)
    }

    private static func refusal(_ error: JSONValue?, status: Int) -> PlayError {
        let code = error?["code"]?.string ?? "request_failed"
        let details = error?["details"]
        let isQueued = code == "room_queued"
        let hasDelay = isQueued || code == "connection_capacity" || (code == "rate_limited" && status == 429)
        return PlayError(code, status: status,
                         retryAfter: hasDelay ? Duration(milliseconds: details?["retryAfterMs"]?.double) : nil,
                         queuePosition: isQueued ? details?["position"]?.int : nil)
    }
}

extension RawJSON {
    init(encoding value: some Encodable) throws {
        self.init(trusted: String(decoding: try JSONEncoder().encode(value), as: UTF8.self))
    }

    /// An answer in another form than the protocol describes counts as a broken service.
    func decoded<Value: Decodable>(as type: Value.Type = Value.self) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: Data(text.utf8))
        } catch {
            throw PlayError.serviceUnavailable
        }
    }
}
