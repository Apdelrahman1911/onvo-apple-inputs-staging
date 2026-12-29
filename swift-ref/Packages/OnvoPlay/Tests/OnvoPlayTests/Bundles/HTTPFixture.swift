import Foundation

/// A tiny HTTP server on the loopback address, for downloads that go wrong in every way.
final class HTTPFixture: @unchecked Sendable {
    struct Request: Sendable {
        let target: String
        let headers: String
    }

    /// Writes one answer to the client. Sleeping in here slows down only this answer.
    typealias Answer = @Sendable (Request, Client) -> Void

    struct Client: Sendable {
        let socket: Int32

        /// False once the client is gone.
        @discardableResult func write(_ data: Data) -> Bool {
            data.withUnsafeBytes { bytes in
                var sent = 0
                while sent < bytes.count {
                    let count = send(socket, bytes.baseAddress! + sent, bytes.count - sent, Self.flags)
                    guard count > 0 else { return false }
                    sent += count
                }
                return true
            }
        }

        func head(_ status: String, _ headers: [String: String]) {
            let lines = headers.map { "\($0.key): \($0.value)\r\n" }.joined()
            write(Data("HTTP/1.1 \(status)\r\n\(lines)Connection: close\r\n\r\n".utf8))
        }

        func ok(_ body: Data) {
            head("200 OK", ["Content-Length": String(body.count)])
            write(body)
        }

        #if canImport(Darwin)
        private static let flags: Int32 = 0
        #else
        private static let flags = Int32(MSG_NOSIGNAL)
        #endif
    }

    let url: URL
    private let address: sockaddr_in
    private let ended = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var stopped = false
    private var answers: [String: Answer] = [:]
    private var log: [Request] = []

    init() throws {
        #if canImport(Darwin)
        signal(SIGPIPE, SIG_IGN)
        let listener = socket(AF_INET, SOCK_STREAM, 0)
        #else
        let listener = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #endif
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, length) == 0 && listen(listener, 16) == 0 && getsockname(listener, $0, &length) == 0
            }
        }
        guard bound else { throw CocoaError(.fileReadUnknown) }
        self.address = address
        url = URL(string: "http://127.0.0.1:\(UInt16(bigEndian: address.sin_port))")!
        Thread.detachNewThread { [self] in
            while true {
                let client = accept(listener, nil, nil)
                if client < 0 || lock.withLock({ stopped }) { break }
                Thread.detachNewThread { [self] in serve(client); close(client) }
            }
            close(listener)
            ended.signal()
        }
    }

    /// Returns when the port refuses connections. The thread that waits for clients closes the
    /// socket itself, so that its number cannot be reused under it. One last client wakes it.
    func stop() {
        lock.withLock { stopped = true }
        #if canImport(Darwin)
        let client = socket(AF_INET, SOCK_STREAM, 0)
        #else
        let client = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #endif
        var address = address
        _ = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(client, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        ended.wait()
        close(client)
    }

    /// Answers requests for a path, without its query.
    func on(_ path: String, _ answer: @escaping Answer) { lock.withLock { answers[path] = answer } }
    var requests: [Request] { lock.withLock { log } }

    private func serve(_ client: Int32) {
        var bytes: [UInt8] = []
        var chunk = [UInt8](repeating: 0, count: 4096)
        while !bytes.suffix(4).elementsEqual("\r\n\r\n".utf8) {
            let count = recv(client, &chunk, chunk.count, 0)
            guard count > 0 else { return }
            bytes += chunk[..<count]
        }
        let head = String(decoding: bytes, as: UTF8.self)
        let request = Request(target: String(head.split(separator: " ")[1]), headers: head.lowercased())
        let path = String(request.target.split(separator: "?")[0])
        let answer = lock.withLock { log.append(request); return answers[path] }
        guard let answer else { return Client(socket: client).head("404 Not Found", ["Content-Length": "0"]) }
        answer(request, Client(socket: client))
    }
}
