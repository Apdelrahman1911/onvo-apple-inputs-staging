import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Sends one archive to the CDN in pieces. The CDN remembers what arrived, so a transfer that
/// was cut off goes on after the last piece, also after hours.
struct GameCDN: Sendable {
    /// Sends one request without following redirects. Throws when there is no answer.
    /// `progress` counts the bytes of the body that left the phone.
    typealias Exchange = @Sendable (_ request: URLRequest, _ body: Data?, _ progress: @escaping @Sendable (Int) -> Void)
        async throws -> (data: Data, status: Int)

    enum Failure: Error, Equatable {
        /// No answer, even after another try. Going on later is safe.
        case offline
        /// The CDN has trouble. Going on later is safe.
        case unavailable
        /// The token does not count any more. A new permit for the same archive goes on.
        case permitEnded
        /// This upload is over or holds something else. Only a new archive helps.
        case unusable
        /// Everything arrived, but the check takes longer than usual.
        case slow
        case refused
    }

    /// The token goes to exactly this address and nowhere else.
    static let address = "https://cdn.oblien.com/api/uploads"
    private static let largestChunk = 32 * 1024 * 1024
    private static let attempts = 3
    /// Every half second for three minutes.
    private static let checks = 360

    var exchange: Exchange = GameCDN.live
    var sleep: Sleep = Pause.real

    /// What the CDN knows about an upload.
    private struct Job: Decodable {
        struct Chunk: Decodable {
            let bytes: Int
            let sha256: String
        }

        struct File: Decodable {
            let id: String
            let name: String
            let size: Int
            let received: Int
            /// By the place where they begin.
            let chunks: [String: Chunk]?
        }

        let id: String
        let status: String
        let chunkBytes: Int
        let files: [File]

        var isOver: Bool { ["failed", "expired", "canceled", "cleaning"].contains(status) }
    }

    private struct Answer: Decodable {
        let upload: Job?
        let received: Int?
    }

    /// The CDN and the phone disagree about what has arrived. Asking again settles it.
    private struct OutOfStep: Error {}

    /// Returns when the CDN has the whole archive and has checked it.
    /// - Parameter progress: the bytes that are there. It starts with what arrived earlier.
    func transfer(_ archive: URL, size: Int, permit: GameUploadPermit, progress: @escaping @Sendable (Int) -> Void) async throws {
        guard permit.uploadUrl == Self.address, !permit.uploadToken.isEmpty, Self.isID(permit.uploadId) else { throw Failure.refused }
        // The system reads the parts that are needed and forgets them again. Reading them one by one
        // could leave all of them in memory until the thread ends.
        guard let archive = try? Data(contentsOf: archive, options: .alwaysMapped), archive.count == size else { throw Failure.unusable }
        var disagreements = 0
        while true {
            var job = try await open(archive, size: size, permit: permit)
            do {
                if job.status == "receiving" {
                    try await sendRest(of: archive, size: size, job: job, permit: permit, progress: progress)
                    _ = try await send("/\(permit.uploadId)/complete", "POST", permit)
                } else {
                    progress(size)
                }
                for _ in 0..<Self.checks where job.status != "ready" {
                    job = try await state(send("/\(permit.uploadId)", "GET", permit), permit)
                    if job.status != "ready" { try await sleep(.milliseconds(500)) }
                }
                guard job.status == "ready" else { throw Failure.slow }
                return
            } catch is OutOfStep {
                disagreements += 1
                guard disagreements < Self.attempts else { throw Failure.unusable }
            }
        }
    }

    /// Begins the upload, or finds out how far it is.
    private func open(_ archive: Data, size: Int, permit: GameUploadPermit) async throws -> Job {
        let job = try await state(send("", "POST", permit), permit)
        guard job.files.count == 1, let file = job.files.first, file.name == "game.zip", file.size == size,
              (0...size).contains(file.received), (1...Self.largestChunk).contains(job.chunkBytes), Self.isID(file.id)
        else { throw Failure.unusable }
        // What is there must be the same archive, or the CDN would check it for nothing.
        for (start, chunk) in file.chunks ?? [:] {
            guard let start = Int(start), start >= 0, (1...Self.largestChunk).contains(chunk.bytes), start <= size - chunk.bytes
            else { throw Failure.unusable }
            try Task.checkCancellation()
            guard Self.digest(archive[start ..< start + chunk.bytes]) == chunk.sha256 else { throw Failure.unusable }
        }
        return job
    }

    private func state(_ answer: Answer, _ permit: GameUploadPermit) throws -> Job {
        guard let job = answer.upload, job.id == permit.uploadId, !job.isOver else { throw Failure.unusable }
        return job
    }

    private func sendRest(of archive: Data, size: Int, job: Job, permit: GameUploadPermit,
                          progress: @escaping @Sendable (Int) -> Void) async throws {
        let file = job.files[0]
        var start = file.received
        progress(start)
        while start < size {
            let chunk = archive.subdata(in: start ..< start + min(job.chunkBytes, size - start))
            let begin = start
            let answer = try await send("/\(permit.uploadId)/files/\(file.id)", "PUT", permit, chunk: chunk, at: begin) { progress(begin + $0) }
            start += chunk.count
            guard answer.received == start else { throw OutOfStep() }
            progress(start)
        }
    }

    // MARK: One request

    /// An answer can get lost, so a request is repeated with the same bytes.
    private func send(_ path: String, _ method: String, _ permit: GameUploadPermit, chunk: Data? = nil, at offset: Int = 0,
                      progress: @escaping @Sendable (Int) -> Void = { _ in }) async throws -> Answer {
        guard let url = URL(string: Self.address + path) else { throw Failure.refused }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpShouldHandleCookies = false
        request.setValue("Bearer " + permit.uploadToken, forHTTPHeaderField: "Authorization")
        if let chunk {
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.setValue(String(offset), forHTTPHeaderField: "Upload-Offset")
            request.setValue(Self.digest(chunk), forHTTPHeaderField: "Upload-Checksum")
        } else if method == "POST" {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let body = chunk ?? (method == "POST" ? Data("{}".utf8) : nil)

        var failure = Failure.offline
        for attempt in 0..<Self.attempts {
            if attempt > 0 { try await sleep(.milliseconds(350 << (attempt - 1))) }
            try Task.checkCancellation()
            let answer: (data: Data, status: Int)
            do {
                answer = try await exchange(request, body, progress)
            } catch {
                try Task.checkCancellation()
                failure = .offline
                continue
            }
            switch answer.status {
            case 200..<300:
                guard let answer = try? JSONDecoder().decode(Answer.self, from: answer.data) else { throw Failure.refused }
                return answer
            case 408, 429, 500...: failure = .unavailable
            case 401, 403: throw Failure.permitEnded
            case 404, 410: throw Failure.unusable
            // Only a request that changes the upload can come at the wrong moment.
            case let status where [409, 412, 416, 422].contains(status) && !path.isEmpty && method != "GET": throw OutOfStep()
            default: throw Failure.refused
            }
        }
        throw failure
    }

    // MARK: Parts

    /// It becomes a part of an address.
    private static func isID(_ text: String) -> Bool {
        (1...160).contains(text.utf8.count) && text.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
