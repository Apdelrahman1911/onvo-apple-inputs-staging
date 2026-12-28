import Foundation

/// Answers the requests of `APIClient` and of the image loader in demo mode.
final class DemoURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        // Nothing may leave the device: an address that was not recorded has to be visible as missing.
        DemoMode.isActive && ["http", "https"].contains(request.url?.scheme)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        #if DEBUG
        let answer = DemoServer.shared.answer(request)
        // Long enough to see that something loads, short enough not to wait for it.
        let wait: TimeInterval = DemoMode.scenario == .slow ? 4 : 0.05
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + wait) { [self] in
            guard let url = request.url, let client else { return }
            let head = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": answer.type])!
            client.urlProtocol(self, didReceive: head, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(self, didLoad: answer.body)
            client.urlProtocolDidFinishLoading(self)
        }
        #endif
    }

    override func stopLoading() {}
}
