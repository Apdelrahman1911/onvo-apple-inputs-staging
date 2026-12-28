import Foundation

/// Why a post was refused, as far as the composer can do something about it.
enum PublishProblem: Equatable {
    /// The room closed, filled up or was locked meanwhile.
    case roomGone
    /// The game, the film or the song is no longer there.
    case attachmentGone
    /// The server does not know the uploaded file any more.
    case uploadLost
    case tooFast
    /// The storage of the account is full.
    case storageFull
    case other

    init(_ error: APIError, attachment: PostAttachment?) {
        switch (error.httpStatus, attachment) {
        case (429, _): self = .tooFast
        // The only refusal that says its reason in the message instead of the code.
        case (400, .photo) where error.message == "invalid_upload": self = .uploadLost
        case (404, .game(let share)), (409, .game(let share)), (422, .game(let share)):
            self = share.kind == .room ? .roomGone : .attachmentGone
        case (404, .catalog): self = .attachmentGone
        default: self = .other
        }
    }

    /// For the upload before it.
    init(upload error: any Error) {
        guard let error = error as? APIError else {
            self = .other
            return
        }
        switch error.httpStatus {
        case 403: self = .storageFull
        case 429: self = .tooFast
        default: self = .other
        }
    }
}
