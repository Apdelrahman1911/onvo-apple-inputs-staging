import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension URLSessionConfiguration {
    /// Nothing is remembered between requests: no cookies, no cache, no credentials.
    /// `GuestPass` keeps the only cookie the service needs.
    static func play() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        #if !canImport(FoundationNetworking)
        configuration.waitsForConnectivity = false
        configuration.networkServiceType = .responsiveData
        #endif
        return configuration
    }
}

final class URLSessionTransport: PlayTransport {
    /// Far above any answer of the play service.
    private static let maxResponseBytes = 4 << 20
    private static let deadline: TimeInterval = 8

    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.play()
        configuration.timeoutIntervalForRequest = Self.deadline
        configuration.timeoutIntervalForResource = Self.deadline
        session = URLSession(configuration: configuration, delegate: RedirectRefusal(), delegateQueue: nil)
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var outgoing = URLRequest(url: request.url)
        outgoing.httpMethod = request.method
        for (name, value) in request.headers { outgoing.setValue(value, forHTTPHeaderField: name) }
        outgoing.httpBody = request.body.map { Data($0.utf8) }
        do {
            let (data, response) = try await session.data(for: outgoing)
            guard let response = response as? HTTPURLResponse, data.count <= Self.maxResponseBytes else {
                throw PlayError.serviceUnavailable
            }
            return HTTPResponse(status: response.statusCode, body: String(decoding: data, as: UTF8.self),
                                setCookie: response.value(forHTTPHeaderField: "Set-Cookie"))
        } catch let error as URLError {
            throw PlayError(error)
        } catch is CancellationError {
            throw PlayError.cancelled
        }
    }
}

extension PlayError {
    static let serviceUnavailable = PlayError("service_unavailable")
    static let connectionLost = PlayError("connection_lost")

    fileprivate init(_ error: URLError) {
        switch error.code {
        case .cancelled: self = .cancelled
        case .timedOut: self = .timeout
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
             .dataNotAllowed, .internationalRoamingOff, .callIsActive:
            self = .offline
        default: self = .serviceUnavailable
        }
    }
}
