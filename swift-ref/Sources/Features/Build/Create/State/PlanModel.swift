import Foundation
import Observation
import UIKit

/// The idea on the Create page, until it goes into a chat. Every change is kept on this phone.
@MainActor
@Observable
final class PlanModel {
    enum ReferenceState { case known, loading, missing }

    var plan = GamePlan() {
        didSet { if plan != oldValue { keep() } }
    }
    private(set) var picture: UIImage?
    private(set) var referenceState = ReferenceState.known
    private(set) var preset: IdeaPreset?

    @ObservationIgnored let api: OnvoAPI
    @ObservationIgnored private let store: PlanStore
    @ObservationIgnored private var dice = IdeaDice()
    @ObservationIgnored private var account: String?
    @ObservationIgnored private var hasAccount = false
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var pictureData: Data?
    /// The picture is on disk already.
    @ObservationIgnored private var isPictureKept = true

    init(api: OnvoAPI, store: PlanStore = .shared) {
        self.api = api
        self.store = store
    }

    // MARK: Account

    /// Reads the plan of this account. What a guest has begun goes with them into the account.
    func use(_ next: String?) async {
        guard !hasAccount || next != account else { return }
        let isSignIn = hasAccount && account == nil && next != nil && !plan.isEmpty
        account = next
        hasAccount = true
        if isSignIn { return keep() }
        saving?.cancel()
        let kept = await store.load(for: next)
        guard account == next else { return }
        // Somebody may have typed, or come from Remix, while the file was read.
        if plan.idea.isEmpty, picture == nil, let kept {
            let remixed = plan.reference
            pictureData = kept.picture
            picture = kept.picture.flatMap(UIImage.init(data:))
            isPictureKept = true
            plan = kept.plan
            if let remixed { plan.reference = remixed }
        }
        await checkReference()
    }

    /// Signed out: nothing stays on this phone.
    func forget() {
        clear()
        let (store, turn) = (store, PlanStore.turn)
        Task { await store.erase(turn: turn) }
    }

    func startOver() {
        clear()
        keep()
    }

    private func clear() {
        saving?.cancel()
        picture = nil
        pictureData = nil
        isPictureKept = true
        referenceState = .known
        preset = nil
        plan = GamePlan()
    }

    /// Shortly after the last change.
    private func keep() {
        guard hasAccount else { return }
        saving?.cancel()
        saving = Task {
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            await write()
        }
    }

    /// Right away, when the app goes to the background.
    func keepNow() {
        guard hasAccount else { return }
        saving?.cancel()
        Task { await write() }
    }

    private func write() async {
        let data = isPictureKept ? nil : pictureData
        isPictureKept = true
        await store.save(plan, picture: data, for: account, turn: PlanStore.turn)
    }

    // MARK: Idea

    /// The dice and the ideas only write into an empty field, or over another idea of theirs.
    var canRoll: Bool { plan.idea.allSatisfy(\.isWhitespace) || preset != nil }

    func type(_ text: String) {
        plan.idea = text
        if let preset, plan.idea != tr(preset.textKey) { self.preset = nil }
    }

    func roll() {
        let index = dice.roll(IdeaPreset.allCases.count)
        choose(IdeaPreset.allCases[index])
    }

    func choose(_ idea: IdeaPreset) {
        preset = idea
        if let index = IdeaPreset.allCases.firstIndex(of: idea) { dice.pick(index) }
        plan.idea = tr(idea.textKey)
    }

    // MARK: Reference

    /// - Returns: false for a game behind a private link. Nobody else could open it.
    @discardableResult
    func remix(_ reference: GamePlan.Reference) -> Bool {
        guard GameID.isValid(reference.id), !GameID.isLink(reference.id) else { return false }
        plan.reference = reference
        Task { await checkReference() }
        return true
    }

    func removeReference() {
        plan.reference = nil
        referenceState = .known
    }

    /// The game may have left the Store since. Without a connection it stays as it is.
    func checkReference() async {
        guard let id = plan.reference?.id else { return }
        referenceState = plan.reference?.title == nil ? .loading : .known
        do {
            let game = try await api.games.card(id)
            guard plan.reference?.id == id else { return }
            plan.reference = GamePlan.Reference(id: id, title: GamePageText.title(game), cover: game.manifest.images.first,
                                                creator: game.creator)
            referenceState = .known
        } catch {
            guard plan.reference?.id == id else { return }
            referenceState = (error as? APIError)?.httpStatus == 404 ? .missing : .known
        }
    }

    // MARK: Picture

    /// Kept small enough for any chat. A photo of an iPhone is neither, so it is drawn again.
    func add(_ image: UIImage) {
        let longest = max(image.size.width * image.scale, image.size.height * image.scale)
        let factor = min(1, 1600 / max(longest, 1))
        let size = CGSize(width: image.size.width * image.scale * factor, height: image.size.height * image.scale * factor)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = small.jpegData(compressionQuality: 0.82) else { return }
        picture = small
        pictureData = data
        isPictureKept = false
        plan.hasPicture = true
        keep()
    }

    func removePicture() {
        picture = nil
        pictureData = nil
        isPictureKept = true
        plan.hasPicture = false
    }
}
