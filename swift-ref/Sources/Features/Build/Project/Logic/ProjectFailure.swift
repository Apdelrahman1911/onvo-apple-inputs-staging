import Foundation

/// Why something about an own game did not work. The server's English sentences only choose
/// between texts of the app.
enum ProjectFailure: Error, Equatable {
    case offline, missing, account, exists, gameLimit, buildLimit, conflict, liveChanged, changesRequested, busy
    /// The files are not ready on the server yet.
    case notReady
    case wait, files, server, image, minimum, sameCollection, imageGone, invalid, confirmLive
    /// The newest version still differs after making one from the saved listing.
    case draftMoved

    /// Nil for something nobody waits for any more.
    init?(_ error: any Error) {
        if let failure = error as? ProjectFailure { self = failure; return }
        if let error = error as? MediaUploader.UploadError {
            if case .stillProcessing = error { self = .server } else { self = .image }
            return
        }
        guard let error = APIError.shown(error) else { return nil }
        let words = error.message
        switch error.httpStatus {
        case 0: self = error.rawCode == "network_error" ? .offline : .server
        case 403 where words.contains("Active account"): self = .account
        case 400 where words.contains("Confirm the live"): self = .confirmLive
        case 400 where words.contains("invalid_upload") || error.rawCode == "invalid_upload": self = .image
        case 401, 403, 404: self = .missing
        case 409:
            if words.contains("already registered") || words.contains("Reserved") { self = .exists }
            else if words.contains("Game limit") { self = .gameLimit }
            else if words.contains("Release limit") { self = .buildLimit }
            else if words.contains("live release changed") { self = .liveChanged }
            else if words.contains("Changes requested") { self = .changesRequested }
            else if words.contains("already in progress") { self = .busy }
            else if words.contains("Wait for a ready") { self = .notReady }
            else { self = .conflict }
        case 422:
            if words.contains("no longer in draft") { self = .imageGone }
            else if words.contains("game image") { self = .image }
            else if words.contains("Minimum players") || words.contains("two seats") { self = .minimum }
            else if words.contains("collection names") { self = .sameCollection }
            else { self = .invalid }
        case 429: self = .wait
        case 503 where words.contains("Game files") || words.contains("Game file storage"): self = .files
        case 500...: self = .server
        default: self = .invalid
        }
    }

    var key: String {
        switch self {
        case .offline: "studio.error.connection"
        case .missing: "studio.error.missing"
        case .account: "studio.error.account"
        case .exists: "studio.error.exists"
        case .gameLimit: "studio.error.gameLimit"
        case .buildLimit: "studio.error.buildLimit"
        case .conflict, .imageGone: "studio.error.draftChanged"
        case .liveChanged: "studio.impact.stale"
        case .changesRequested: "studio.store.result.changes"
        case .busy: "studio.error.busy"
        case .wait, .notReady: "studio.error.wait"
        case .files: "studio.error.files"
        case .server: "studio.error.server"
        case .image: "studio.art.error.upload"
        case .minimum: "studio.players.minimum.error"
        case .sameCollection: "studio.players.data.duplicate"
        case .invalid: "studio.error.invalid"
        case .confirmLive: "studio.error.confirmLive"
        case .draftMoved: "studio.link.draftChanged"
        }
    }
}
