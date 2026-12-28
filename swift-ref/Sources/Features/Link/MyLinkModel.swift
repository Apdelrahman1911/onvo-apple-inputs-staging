import Foundation
import Observation
import UIKit

/// The own address: its code, the full profile behind it, and the question to yourself.
@MainActor @Observable
final class MyLinkModel {
    enum Test { case idle, sending, sent }

    let username: String
    let url: URL
    private(set) var code: UIImage?
    /// With badges and bio. Until it arrives the sheet shows what the session knows.
    private(set) var person: Author
    private(set) var test = Test.idle

    @ObservationIgnored private let api: OnvoAPI

    init(user: Status.User, username: String, api: OnvoAPI) {
        self.username = username
        self.api = api
        url = MemberAddress.profile(username)
        person = Author(id: user.id, username: username, displayName: user.displayName, avatarUrl: user.avatarUrl,
                        isVerified: user.isVerified)
    }

    func load() async {
        if code == nil { code = QRCode.image(for: url) }
        // Only seals and bio depend on it, so a failure is not worth a word.
        if let profile = try? await api.users.profile(idOrUsername: username) { person = profile.author }
    }

    func sendTest() async throws {
        guard test == .idle else { return }
        test = .sending
        do {
            _ = try await api.questions.ask(QuestionDraft(recipient: username, body: tr("mylink.testQuestion"), isAnonymous: true))
            test = .sent
        } catch {
            test = .idle
            throw error
        }
    }
}
