import Observation
import UIKit

/// The anonymous message somebody writes from a profile. It lives as long as the profile is open,
/// so closing the editor keeps the text.
@MainActor @Observable
final class AskModel {
    enum Phase: Equatable {
        case writing, sending
        case failed(AskProblem)
    }

    var text = "" {
        didSet {
            let cut = AskRules.cut(text)
            if cut != text { text = cut }
            if text != oldValue, phase != .sending { phase = .writing }
        }
    }
    var photo: UIImage? {
        didSet { if photo != nil, phase != .sending { phase = .writing } }
    }
    private(set) var phase = Phase.writing
    /// A link that opens the editor does it once, not with every way back to the profile.
    @ObservationIgnored var hasOpened = false

    @ObservationIgnored private let api: OnvoAPI
    /// Uploaded already, so that a second try after a failed send does not upload it again.
    @ObservationIgnored private var uploaded: (photo: UIImage, id: String)?

    init(api: OnvoAPI) { self.api = api }

    var canSend: Bool { phase != .sending && (!AskRules.body(text).isEmpty || photo != nil) }

    var problem: AskProblem? {
        if case .failed(let problem) = phase { return problem }
        return nil
    }

    /// True when it was delivered, or dropped in silence because the other side blocked the
    /// sender: the two must look the same. Nothing is ever sent twice by itself, because
    /// refused questions add up to a ban.
    func send(to recipient: String, isAnonymous: Bool = true) async -> Bool {
        guard canSend else { return false }
        phase = .sending
        do {
            let attachment = try await upload()
            let body = AskRules.body(text)
            _ = try await api.questions.ask(QuestionDraft(recipient: recipient, body: body.isEmpty ? nil : body,
                                                          isAnonymous: isAnonymous, attachment: attachment))
            text = ""
            photo = nil
            uploaded = nil
            phase = .writing
            Haptics.play(.success)
            return true
        } catch is PhotoFailure {
            phase = .failed(.photo)
        } catch {
            phase = APIError.shown(error).map { .failed(AskProblem($0)) } ?? .writing
        }
        if problem != nil { Haptics.play(.failure) }
        return false
    }

    private struct PhotoFailure: Error {}

    private func upload() async throws -> PostAttachment? {
        guard let photo else { return nil }
        if let uploaded, uploaded.photo === photo { return .photo(uploadID: uploaded.id) }
        do {
            let file = try await MediaUploader.upload(image: photo, kind: QuestionDraft.photoKind, api: api)
            guard let id = file.fileId else { throw PhotoFailure() }
            uploaded = (photo, id)
            return .photo(uploadID: id)
        } catch {
            throw PhotoFailure()
        }
    }
}
