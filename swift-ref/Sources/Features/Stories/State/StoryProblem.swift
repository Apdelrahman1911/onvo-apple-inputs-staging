import Foundation

/// Why a story was not published, as far as it matters for what to do next.
enum StoryProblem: Error, Equatable {
    case uploadFailed, storageFull, monthlyFull
    /// One of several, counted from zero. The others that went up are kept.
    case photoFailed(Int)
    /// No free place for another story of mine.
    case limit
    /// There are places, but not for all of them.
    case tooMany(free: Int)
    /// The plan ended since the composer read it.
    case needsPlan
    /// The server takes only one at a time.
    case seriesOff
    case roomGone, roomClosed, gameGone, soloOnly, roomsDown
    case tooFast, other

    init(upload error: any Error) {
        self = switch UploadLimit(error) {
        case .storage: .storageFull
        case .month: .monthlyFull
        case nil: (error as? APIError)?.httpStatus == 429 ? .tooFast : .uploadFailed
        }
    }

    /// - Parameters:
    ///   - kind: what was shared. Nil for a picture.
    ///   - photos: how many went out together.
    init(refusal error: APIError, kind: GameShareKind? = nil, photos: Int = 1) {
        let free = error.details?["remaining"]?.int ?? 0
        self = switch (error.httpStatus, kind) {
        case (429, _) where Self.isLimit(error): free > 0 ? .tooMany(free: free) : .limit
        case (429, _): .tooFast
        case (403, _) where error.message.hasSuffix("require Plus"): .needsPlan
        // While the server is being changed, its database still has the old rule.
        case (409, _) where error.message.hasPrefix("Story publishing"): photos > 1 ? .seriesOff : .limit
        case (404, nil) where photos > 1: .seriesOff
        case (404, .room?): error.message.hasPrefix("Game") ? .gameGone : .roomGone
        case (404, _?): .gameGone
        case (409, .room?): .roomClosed
        case (422, .room?), (422, .invite?): .soloOnly
        case (503, .room?): .roomsDown
        case (400, nil), (404, nil), (422, nil): .uploadFailed
        default: .other
        }
    }

    init(any error: any Error) {
        self = (error as? APIError).map { StoryProblem(refusal: $0) } ?? .other
    }

    /// The same status as for too many requests, so the reason decides. Older servers have a message only.
    static func isLimit(_ error: APIError) -> Bool {
        guard error.httpStatus == 429 else { return false }
        if case .string("story_limit")? = error.details?["reason"] { return true }
        return error.message == "One story per day limit reached"
    }

    /// The photo that has to be looked at.
    var photo: Int? { if case .photoFailed(let index) = self { index } else { nil } }

    /// The card has to be chosen again. Everything else can be sent once more as it is.
    var needsOtherGame: Bool { [.roomGone, .roomClosed, .gameGone, .soloOnly].contains(self) }
}
