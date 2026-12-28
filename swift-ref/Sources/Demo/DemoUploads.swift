#if DEBUG
import Foundation

/// Stands in for the CDN: gives a permit for whatever is asked for, takes the picture and shows it again.
final class DemoUploads: @unchecked Sendable {
    private static let folder = "/cdn/static/demo/uploads/"
    private let lock = NSLock()
    private var pictures: [String: Data] = [:]

    init() {
        // Uploads go through the shared session, which only knows registered protocols.
        URLProtocol.registerClass(DemoURLProtocol.self)
    }

    /// Nil when the request has nothing to do with uploads.
    func answer(_ request: URLRequest, path: String) -> DemoServer.Answer? {
        if path.hasPrefix(Self.folder) {
            return lock.withLock { pictures[path] }.map { DemoServer.Answer(type: "image/jpeg", body: $0) }
        }
        guard request.httpMethod == "POST" else { return nil }
        if path.hasSuffix("/uploads/permit") {
            struct Ask: Decodable { let kind: String }
            guard let body = request.demoBody, let kind = (try? JSONDecoder().decode(Ask.self, from: body))?.kind else { return nil }
            return json(["data": ["upload_token": "demo", "upload_id": "demo", "upload_url": "https://cdn.oblien.com/api/upload", "ttl": 300, "kind": kind]])
        }
        guard request.url?.host == "cdn.oblien.com" else { return nil }
        let id = UUID().uuidString.lowercased(), address = Self.folder + id + ".jpg"
        lock.withLock { pictures[address] = request.demoBody.flatMap(Self.file) }
        return json(["success": true, "ready": true, "file_id": id, "url": "https://demo.onvo.local" + address, "variants": [Any]()])
    }

    /// The one file of a form.
    private static func file(in form: Data) -> Data? {
        let gap = Data("\r\n\r\n".utf8), end = Data("\r\n--".utf8)
        guard let start = form.range(of: gap)?.upperBound,
              let stop = form.range(of: end, options: .backwards)?.lowerBound, start < stop else { return nil }
        return form.subdata(in: start..<stop)
    }

    private func json(_ object: [String: Any]) -> DemoServer.Answer? {
        (try? JSONSerialization.data(withJSONObject: object)).map { DemoServer.Answer(body: $0) }
    }
}

extension URLRequest {
    /// The system hands the body to a protocol as a stream.
    var demoBody: Data? {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 64 << 10)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { return data }
            data.append(contentsOf: buffer[0..<count])
        }
    }
}
#endif
