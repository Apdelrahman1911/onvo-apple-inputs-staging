import Foundation
import Observation

/// A photo or a background that is drawn when its turn comes to go up.
struct StoryFrame: Sendable {
    /// Two frames with the same ID look the same. What went up once is used again.
    let id: String
    var caption: String?
    /// JPEG. Nil when the photo can not be read.
    let picture: @Sendable () async -> Data?
}

/// A finished story on its way.
struct StoryParcel: Sendable {
    enum Content: Sendable {
        /// - frame: a picture of one's own behind the invitation. Nil is the one of the game.
        case game(GameShare, caption: String?, frame: StoryFrame? = nil)
        /// In the order they play. Several go live together or not at all.
        case pictures([StoryFrame])
    }

    let content: Content
    /// Nil is one day.
    var days: Int?
    /// My current story. Without a free place it has to go first.
    var replaces: String?

    var kind: GameShareKind? { if case .game(let share, _, _) = content { share.kind } else { nil } }
}

/// How far the pictures are.
struct StoryUpload: Equatable, Sendable {
    /// From 0 to 1, all of them together.
    let share: Double
    let done: Int
    let total: Int
}

/// Publishes own stories after their composer has closed. The own ring shows how far they are.
@MainActor @Observable
final class StoryPublisher {
    enum Phase: Equatable { case idle, uploading(StoryUpload), sharing }
    enum Outcome: Equatable {
        case published
        case failed(StoryProblem)
        /// The one before is still on its way. The second tap means the same story.
        case busy
    }

    private(set) var phase = Phase.idle
    var isBusy: Bool { phase != .idle }
    /// How often it worked in this login.
    private(set) var published = 0

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private let upload: Upload
    /// File ids of the frames that are up already, for a second attempt.
    @ObservationIgnored private var files: [String: String] = [:]
    /// How much of each frame has gone out, in the attempt that runs.
    @ObservationIgnored private var shares: [Double] = []
    /// What went out already in this login. The tray may not know it yet.
    @ObservationIgnored private var sent: Set<String> = []
    @ObservationIgnored private var isOver = false

    typealias Upload = (_ picture: Data, _ progress: @escaping @Sendable (Double) -> Void) async throws -> String

    init(api: OnvoAPI, sleep: @escaping Sleep = Pause.real, upload: Upload? = nil) {
        self.api = api
        self.sleep = sleep
        self.upload = upload ?? { picture, progress in
            let file = try await MediaUploader.upload(data: picture, kind: .story, uploads: api.uploads, progress: progress)
            guard let id = file.fileId else { throw MediaUploader.UploadError.malformedResponse }
            return id
        }
    }

    /// When the account signs out. A story that is still uploading must not appear under the next one.
    func end() { isOver = true }

    /// - Parameter me: my account ID, to find the story when the answer gets lost.
    func publish(_ parcel: StoryParcel, tray: StoryTray, me: String?) async -> Outcome {
        guard !isBusy else { return .busy }
        phase = .sharing
        defer { phase = .idle }

        let request: Request
        switch parcel.content {
        case .game(let share, let caption, let frame):
            if let frame, let problem = await uploadAll([frame]) { return .failed(problem) }
            request = .one(NewStory(content: .game(share), picture: frame.flatMap { files[$0.id] }, caption: caption, days: parcel.days))
        case .pictures(let frames):
            if let problem = await uploadAll(frames) { return .failed(problem) }
            let photos = frames.compactMap { frame in
                files[frame.id].map { NewPhotoStories.Photo(upload_id: $0, caption: frame.caption) }
            }
            guard photos.count == frames.count, let first = photos.first else { return .failed(.uploadFailed) }
            request = photos.count > 1 ? .several(NewPhotoStories(photos: photos, duration_days: parcel.days))
                : .one(NewStory(content: .photo(uploadID: first.upload_id), caption: first.caption, days: parcel.days))
        }
        guard !isOver else { return .failed(.other) }
        phase = .sharing
        // Only now, so that a failed upload costs nobody their current story.
        if let old = parcel.replaces, tray.story(old).map(tray.isOver) != true {
            do {
                try await tray.delete(old)
            } catch {
                return .failed(StoryProblem(any: error))
            }
        }
        return await send(request, parcel, tray: tray, me: me)
    }

    // MARK: Sending

    private enum Request: Sendable {
        case one(NewStory)
        case several(NewPhotoStories)

        var count: Int { if case .several(let stories) = self { stories.photos.count } else { 1 } }

        func send(_ api: OnvoAPI) async throws -> [String] {
            switch self {
            case .one(let story): [try await api.stories.create(story)]
            case .several(let stories): try await api.stories.create(stories)
            }
        }
    }

    private func send(_ request: Request, _ parcel: StoryParcel, tray: StoryTray, me: String?) async -> Outcome {
        let start = Date()
        // With a plan there may be a story from a moment ago, and that is not this one.
        let known = sent.union(tray.own(me).map(\.id)).union([parcel.replaces].compactMap { $0 })
        let outcome = await CarefulPublish(
            send: { [api, requests = tray.requests] in
                let ids = try await requests.tapped(isFinal: StoryProblem.isLimit) { try await request.send(api) }
                await self.remember(ids)
                return ids.first ?? ""
            },
            find: {
                // Several appear together, so one of them is enough to know.
                let ids = try await tray.fetch(atOnce: true).filter { $0.isNew(since: start, by: me) && !known.contains($0.id) }.map(\.id)
                await self.remember(ids)
                return ids.first
            },
            pause: { [sleep] in try? await sleep(.seconds(2)) }
        ).run()
        switch outcome {
        case .published:
            files = [:]
            published += 1
            await tray.refresh(.changed)
            return .published
        case .unconfirmed: return .failed(.other)
        case .refused(let error):
            let problem = StoryProblem(refusal: error, kind: parcel.kind, photos: request.count)
            switch problem {
            case .uploadFailed: files = [:]
            // Somebody published on another device. Then the composer can say how many places are left.
            case .limit, .tooMany: await tray.refresh(.changed)
            default: break
            }
            return .failed(problem)
        }
    }

    private func remember(_ ids: [String]) { sent.formUnion(ids) }

    // MARK: Uploading

    /// Nil when all of them are up.
    private func uploadAll(_ frames: [StoryFrame]) async -> StoryProblem? {
        shares = frames.map { files[$0.id] == nil ? 0 : 1 }
        report()
        var problems: [Int: StoryProblem] = [:]
        await threeAtATime(frames.indices.filter { shares[$0] < 1 }) { index in
            problems[index] = await self.uploadOne(frames[index], at: index)
            return problems.isEmpty && !self.isOver
        }
        guard let first = problems.keys.min(), let problem = problems[first] else { return nil }
        return problem == .uploadFailed && frames.count > 1 ? .photoFailed(first) : problem
    }

    private func uploadOne(_ frame: StoryFrame, at index: Int) async -> StoryProblem? {
        guard let picture = await frame.picture() else { return .uploadFailed }
        do {
            files[frame.id] = try await upload(picture) { [weak self] share in
                // The last step belongs to the answer with the file id.
                Task { @MainActor in self?.report(min(share, 0.98), of: index) }
            }
            report(1, of: index)
            return nil
        } catch {
            return StoryProblem(upload: error)
        }
    }

    private func report(_ share: Double, of index: Int) {
        // News of an earlier attempt can come late.
        guard case .uploading = phase, shares.indices.contains(index), share > shares[index] else { return }
        shares[index] = share
        report()
    }

    private func report() {
        let total = max(1, shares.count)
        phase = .uploading(StoryUpload(share: shares.reduce(0, +) / Double(total), done: shares.filter { $0 >= 1 }.count, total: total))
    }
}

private extension Story {
    /// Clocks of phones and servers are never quite the same.
    func isNew(since start: Date, by me: String?) -> Bool {
        guard let me, user.id == me, let created = RelativeTime.date(from: createdAt) else { return false }
        return created >= start.addingTimeInterval(-20)
    }
}
