import Observation
import SwiftUI
import UIKit

/// A new story while it is made. Each kind keeps its work when the person looks at another one.
@MainActor @Observable
final class StoryComposerModel {
    /// Brings one picked photo here, maybe from iCloud. Nil when it can not be opened.
    typealias PhotoSource = @Sendable () async -> UIImage?

    var kind = SavedStory.Kind.photo {
        didSet {
            guard kind != oldValue else { return }
            color()
            changed()
        }
    }
    /// Somebody has chosen what to begin with. Until then there is nothing to edit.
    private(set) var isBegun = false
    /// The words of a game or a story of text. Photos have their own.
    private var words = ""
    /// What lies on a game or a background. Photos have their own.
    private var board = StoryArt()
    private(set) var game: GameRef?
    private(set) var roll = StoryRoll()
    /// Small versions for the row, by the ID of the photo.
    private(set) var thumbs: [String: UIImage] = [:]
    /// Photos that are still on their way.
    private(set) var loading: Set<String> = []
    /// Another photo for the place of this one is on its way.
    private(set) var isReplacing = false
    /// A picked photo could not be opened.
    var photoFailed = false
    /// The photo on the table in full size, or small until it is decoded.
    private(set) var photo: UIImage? { didSet { color() } }
    /// The picture of the game that stands behind everything.
    private(set) var cover: UIImage? { didSet { color() } }
    /// The photo or the cover in the colors of the look. Nil while there is nothing to change.
    private(set) var colored: UIImage?
    /// The photos that lie on a story, by the names of their files.
    private(set) var layers: [String: UIImage] = [:]
    var background = StoryBackground.ink { didSet { if background != oldValue { changed() } } }
    var days = 1 { didSet { if days != oldValue { changed() } } }
    /// Why the last attempt did not work, when something in here has to change.
    private(set) var problem: StoryProblem?
    private(set) var isPreparing = false
    let crop = CropController()

    @ObservationIgnored private let account: String?
    @ObservationIgnored private let store: StoryDraftStore
    @ObservationIgnored private let saver = Debouncer(delay: .milliseconds(500))
    /// The photos as JPEG. Twenty decoded ones would not fit into the memory.
    @ObservationIgnored private var files: [String: Data] = [:]
    @ObservationIgnored private var unsaved: Set<String> = []
    /// The photo that `photo` shows.
    @ObservationIgnored private var shown: String?
    @ObservationIgnored private var coloring: Task<Void, Never>?
    /// The replacement that was chosen last. An earlier one that comes later is dropped.
    @ObservationIgnored private var replacement: UUID?
    @ObservationIgnored private var given: SavedStory?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var isOver = false
    /// The draft on this device is a story that is on its way out or did not get through. Nothing
    /// may write over it until this one is shared.
    @ObservationIgnored private var isTaken = false
    /// The draft on this device is the one in here.
    @ObservationIgnored private var ownsDraft = false

    init(account: String?, store: StoryDraftStore = .shared) {
        self.account = account
        self.store = store
        crop.onFrame = { [weak self] in self?.framed($0) }
    }

    // MARK: What the view asks

    private var hasPhotoOnTable: Bool { kind == .photo && roll.current != nil }

    var caption: String {
        get { hasPhotoOnTable ? roll.current?.caption ?? "" : words }
        set {
            guard newValue != caption else { return }
            if hasPhotoOnTable { roll.current?.caption = newValue } else { words = newValue }
            changed()
            findGame()
        }
    }

    var fits: Bool {
        get { roll.current?.fits ?? false }
        set {
            guard newValue != fits else { return }
            roll.current?.fits = newValue
            changed()
        }
    }

    /// What was drawn and put on the picture that is on the table.
    var art: StoryArt {
        get { hasPhotoOnTable ? roll.current?.art ?? StoryArt() : board }
        set {
            let old = art
            guard newValue != old else { return }
            if hasPhotoOnTable { roll.current?.art = newValue } else { board = newValue }
            if old.look != newValue.look { color() }
            changed()
        }
    }

    /// The game that people see on the story.
    var shownGame: GameRef? { hasPhotoOnTable ? roll.current?.game?.ref : game }

    /// A picture of one's own can only name a game, at the end of its words. That works on every
    /// server. An invitation or a room needs a story that holds both.
    private var link: String? {
        guard let game, kind == .text || (kind == .game && game.kind == .game && !board.isEmpty) else { return nil }
        return SharePlan(game: game.id, isMultiplayer: false).address().absoluteString
    }

    var left: Int { hasPhotoOnTable ? roll.current?.left ?? 0 : StoryCaption.left(for: words, besides: link) }
    var hasContent: Bool { !snapshot.isEmpty }
    /// What the sheet was opened with is not worth a question.
    var asksBeforeLeaving: Bool { hasContent && snapshot != given }

    var canShare: Bool {
        guard !isPreparing else { return false }
        return switch kind {
        case .game: game != nil && left >= 0
        case .photo: !roll.isEmpty && loading.isEmpty && !isReplacing && roll.photos.allSatisfy { $0.left >= 0 }
        case .text: (game != nil || !board.isEmpty || words.contains { !$0.isWhitespace }) && left >= 0
        }
    }

    // MARK: Start

    /// - Parameter restores: false while a story is on its way out. The draft is that story then,
    ///   and it has to stay as it is in case it fails.
    func start(with draft: StoryDraft, problem: StoryProblem?, restores: Bool) async {
        guard !hasStarted else { return }
        hasStarted = true
        let restores = restores && draft.photos.isEmpty
        let saved = restores ? await store.load(for: account) : nil
        ownsDraft = saved != nil
        isTaken = !restores
        if let saved {
            kind = saved.story.kind
            words = saved.story.caption
            game = saved.story.game?.ref
            board = saved.story.art
            roll = saved.story.roll
            background = saved.story.background
            days = saved.story.days
            files = saved.photos
            if let index = problem?.photo, roll.photos.indices.contains(index) { roll.select(roll.photos[index].id) }
            isBegun = true
            showCurrent()
        }
        self.problem = problem
        if problem?.needsOtherGame == true { game = nil }
        if !draft.art.isEmpty { board = draft.art }
        if let new = draft.game {
            game = GameRef(new, kind: draft.room == nil ? draft.kind : .room, room: draft.room?.id)
            kind = .game
            isBegun = true
        }
        if saved == nil { given = snapshot }
        isReady = true
        Task { await makeThumbs() }
        Task { await openLayers() }
        await add(draft.photos)
    }

    /// Small copies of the photos of a draft.
    private func makeThumbs() async {
        await threeAtATime(roll.photos.map(\.id)) { [weak self] id in
            guard let self, let file = self.files[id] else { return true }
            let thumb = await Task.detached { PickedPhoto.decode(file).flatMap(Self.thumb) }.value
            if self.roll.index(of: id) != nil { self.thumbs[id] = thumb }
            return true
        }
    }

    /// Begins with words on a background.
    func write() {
        withOnvoAnimation {
            if !hasContent { background = .candy }
            kind = .text
            isBegun = true
        }
    }

    // MARK: Game

    func pick(_ ref: GameRef) {
        // It names the game, no more. So does a story of words.
        let plain = ref.plain
        withOnvoAnimation {
            if isBegun, hasPhotoOnTable {
                roll.current?.game = SavedGame(plain)
            } else if isBegun, kind == .text {
                game = plain
            } else {
                game = ref
                kind = .game
                isBegun = true
            }
            problem = nil
        }
        changed()
    }

    /// Without its game, what was made on it stays on a background.
    func removeGame() {
        withOnvoAnimation {
            if hasPhotoOnTable { roll.current?.game = nil } else {
                game = nil
                kind = .text
            }
        }
        changed()
    }

    /// The picture of the game, for its look and for drawing on it.
    func show(cover address: String?) async {
        guard let url = MediaURL.resolve(address) else { return cover = nil }
        let picture = try? await ImagePipeline.shared.image(for: ImageRequest(url: url, target: .detail)).image
        if !Task.isCancelled { cover = picture }
    }

    /// - Parameter picture: of this version of the game.
    func use(shot: Int, picture: String?) {
        guard let game else { return }
        self.game = game.with(shot: shot, image: picture)
        changed()
    }

    func use(kind: GameShareKind) {
        guard let game else { return }
        self.game = game.with(kind: kind)
        changed()
    }

    private func findGame() {
        guard isReady, kind == .game, let found = PastedGame.trailing(in: words), found.game.share != nil else { return }
        let whole = words
        // A text field does not accept another text while it reports its own.
        Task {
            guard words == whole, kind == .game else { return }
            words = found.caption
            pick(found.game.ref)
        }
    }

    // MARK: Photos

    /// They stand in the row at once, in the order they were picked, and fill up one after the other.
    func add(_ sources: [PhotoSource]) async {
        guard !sources.isEmpty, !isOver else { return }
        crop.settle()
        let new = sources.map { (id: UUID().uuidString, source: $0) }
        withOnvoAnimation {
            let wasBegun = isBegun
            let canvas = board
            if roll.isEmpty { board = StoryArt() }
            kind = .photo
            isBegun = true
            problem = nil
            let isFirst = roll.isEmpty
            roll.add(new.map(\.id), caption: words, art: canvas)
            if isFirst, wasBegun, let game { roll.current?.game = SavedGame(game.plain) }
            loading.formUnion(new.map(\.id))
        }
        showCurrent()
        changed()
        await threeAtATime(new.map(\.id)) { [weak self] id in
            guard let self, self.loading.contains(id), let source = new.first(where: { $0.id == id })?.source else { return true }
            let picked = await Self.prepared(source)
            // It was removed in the meantime.
            guard self.loading.remove(id) != nil else { return true }
            if let picked { self.keep(picked, as: id) } else {
                self.photoFailed = true
                self.remove(id, isLost: true)
            }
            return true
        }
    }

    /// The photo on the table makes room for this one, once it is here.
    func replace(with source: @escaping PhotoSource) async {
        guard roll.current != nil else { return await add([source]) }
        let turn = UUID()
        replacement = turn
        isReplacing = true
        let picked = await Self.prepared(source)
        guard replacement == turn else { return }
        isReplacing = false
        guard let picked else { return photoFailed = true }
        let id = UUID().uuidString
        withOnvoAnimation {
            if let old = roll.selected { forget(old) }
            roll.replaceCurrent(with: id)
            problem = nil
        }
        keep(picked, as: id)
    }

    private func keep(_ picked: Picked, as id: String) {
        files[id] = picked.file
        thumbs[id] = picked.thumb
        unsaved.insert(id)
        if roll.selected == id {
            shown = id
            colored = nil
            withOnvoAnimation(OnvoMotion.fade) { photo = picked.photo }
        }
        changed()
    }

    private func forget(_ id: String) {
        files[id] = nil
        thumbs[id] = nil
        loading.remove(id)
        unsaved.remove(id)
    }

    func select(_ id: String) {
        guard roll.selected != id else { return }
        crop.settle()
        roll.select(id)
        showCurrent()
        changed()
    }

    /// - Parameter isLost: nobody wanted it to go, so its words stay.
    func remove(_ id: String, isLost: Bool = false) {
        if roll.selected != id { crop.settle() }
        withOnvoAnimation(OnvoMotion.control) {
            // The last one leaves its words here.
            if roll.count == 1, let last = roll.current {
                if !last.caption.isEmpty { words = last.caption }
                board = last.art
                // Nothing is left to stand on, so it begins again or goes on over a background.
                if last.art.isEmpty, last.caption.isEmpty { isBegun = false } else { kind = .text }
            }
            if isLost { roll.drop(id) } else { roll.remove(id) }
            // The message counts the photos as they stood.
            problem = nil
        }
        forget(id)
        showCurrent()
        changed()
    }

    func move(_ id: String, to place: Int) {
        roll.move(id, to: place)
        problem = nil
        changed()
    }

    private func framed(_ part: CGRect) {
        guard let shown, shown == roll.selected else { return }
        roll.current?.part = part
        changed()
    }

    private func showCurrent() {
        guard let id = roll.selected, let file = files[id] else {
            shown = nil
            photo = nil
            return
        }
        guard shown != id else { return }
        shown = id
        // The colors of the last one do not belong to it.
        colored = nil
        photo = thumbs[id]
        Task {
            let full = await Task.detached { PickedPhoto.decode(file) }.value
            if shown == id, let full { photo = full }
        }
    }

    private struct Picked: @unchecked Sendable {
        let photo: UIImage
        let file: Data
        let thumb: UIImage?
    }

    private static func prepared(_ source: @escaping PhotoSource) async -> Picked? {
        await Task.detached {
            // Drawn again as JPEG, without what the camera wrote about the place.
            guard let photo = await source(), let file = photo.jpegData(compressionQuality: 0.9) else { return nil }
            return Picked(photo: photo, file: file, thumb: thumb(photo))
        }.value
    }

    nonisolated private static func thumb(_ photo: UIImage) -> UIImage? {
        let scale = 480 / max(1, photo.size.width, photo.size.height)
        return photo.preparingThumbnail(of: CGSize(width: photo.size.width * scale, height: photo.size.height * scale))
    }

    // MARK: Looks

    /// Colors the picture behind everything. Quick changes only draw the last one.
    private func color() {
        coloring?.cancel()
        let look = art.look
        guard look != .none, let picture = kind == .photo ? photo : cover else { return colored = nil }
        coloring = Task {
            let done = await Task.detached(priority: .userInitiated) { StoryLooks.apply(look, to: picture) }.value
            if !Task.isCancelled { colored = done }
        }
    }

    // MARK: Things on the picture

    @discardableResult
    func add(_ content: StoryItem.Content, at center: CGPoint? = nil) -> String? {
        guard art.hasRoom else { return nil }
        let item = StoryItem(content, at: center ?? art.freePlace)
        art.items.append(item)
        return item.id
    }

    /// Words that were emptied are gone.
    func write(_ text: StoryText, in id: String?) {
        if let id, art[id] != nil {
            if text.isEmpty { art[id] = nil } else { art[id]?.content = .text(text) }
        } else if !text.isEmpty {
            add(.text(text), at: CGPoint(x: StoryArt.canvas.width / 2, y: StoryArt.canvas.height * 0.42))
        }
    }

    /// A photo on top of the story. What stands in front of it is looked for meanwhile.
    func addLayer(_ source: @escaping PhotoSource) async {
        guard art.hasRoom else { return }
        let layer = await Task.detached { () -> (UIImage, Data)? in
            guard let photo = await source() else { return nil }
            let scale = min(1, 1400 / max(1, photo.size.width, photo.size.height))
            let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
            guard let small = photo.preparingThumbnail(of: size), let file = small.jpegData(compressionQuality: 0.9) else { return nil }
            return (small, file)
        }.value
        guard let (photo, file) = layer else { return photoFailed = true }
        let name = keepLayer(photo, file)
        guard let item = add(.photo(StoryLayer(file: name, aspect: photo.size.width / photo.size.height))) else { return }
        guard let cutout = await StoryCutout.make(from: photo), let data = cutout.pngData() else { return }
        // It can be gone, or on another photo by now.
        guard case .photo(var layer)? = art[item]?.content else { return }
        layer.cutout = keepLayer(cutout, data)
        layer.cutoutAspect = cutout.size.width / cutout.size.height
        art[item]?.content = .photo(layer)
    }

    private func keepLayer(_ image: UIImage, _ file: Data) -> String {
        let name = UUID().uuidString
        layers[name] = image
        files[name] = file
        unsaved.insert(name)
        return name
    }

    /// The photos that lie on a draft that came back.
    private func openLayers() async {
        for name in snapshot.files where roll.index(of: name) == nil {
            guard let file = files[name] else { continue }
            let image = await Task.detached { PickedPhoto.decode(file) }.value
            if let image { layers[name] = image }
        }
    }

    // MARK: Draft

    private var snapshot: SavedStory {
        var arrived = roll
        loading.forEach { arrived.remove($0) }
        return SavedStory(kind: kind, caption: words, game: game.map(SavedGame.init), art: board, roll: arrived, background: background, days: days)
    }

    private func changed() {
        guard isReady, !isOver else { return }
        saver { [weak self] in await self?.save() }
    }

    /// - Parameter always: also what the sheet was opened with, for a story that is sent now.
    func save(always: Bool = false) async {
        guard isReady, !isOver, always || (!isTaken && (ownsDraft || snapshot != given)) else { return }
        saver.cancel()
        ownsDraft = true
        let new = unsaved
        // A write that is dropped leaves its photos to the later one, which has them, too.
        if await store.save(snapshot, photos: files.filter { new.contains($0.key) }, for: account, turn: DraftTurn.next()) {
            unsaved.subtract(new)
        }
    }

    /// The story that was on its way is out.
    func draftIsFree() {
        guard isTaken else { return }
        isTaken = false
        changed()
    }

    /// Nothing writes the draft from here any more.
    private func close() {
        isOver = true
        saver.cancel()
    }

    func discard() {
        close()
        guard ownsDraft else { return }
        let turn = DraftTurn.next()
        Task { [store] in await store.remove(turn: turn) }
    }

    // MARK: Publishing

    /// Hands everything over. From here on the sheet is not needed: pictures are drawn when they go up.
    /// - Parameter longest: how many days the plan allows. Nil where the server knows only one.
    func parcel(replacing old: String?, longest: Int?) async -> StoryParcel? {
        guard canShare else { return nil }
        isPreparing = true
        defer { isPreparing = false }
        crop.settle()
        // The draft stays until the story is out.
        await save(always: true)
        guard let content else {
            problem = .uploadFailed
            return nil
        }
        close()
        let days = min(days, longest ?? 1)
        return StoryParcel(content: content, days: days > 1 ? days : nil, replaces: old)
    }

    private var content: StoryParcel.Content? {
        switch kind {
        case .game:
            guard let game else { return nil }
            guard !board.isEmpty else { return .game(game.draftShare, caption: StoryCaption.joined(words, link: nil)) }
            guard let scene = coverScene else { return nil }
            let frame = StoryFrame(id: ["game", game.id, "\(game.shot)", board.edition].joined(separator: "/"),
                                   caption: StoryCaption.joined(words, link: link)) { await StoryRendering.jpeg(of: scene) }
            return link == nil ? .game(game.draftShare, caption: frame.caption, frame: frame) : .pictures([frame])
        case .text:
            let scene = StoryScene(back: .background(background), art: board, files: files(of: board))
            return .pictures([StoryFrame(id: ["text", background.rawValue, board.edition].joined(separator: "/"),
                                         caption: StoryCaption.joined(words, link: link)) { await StoryRendering.jpeg(of: scene) }])
        case .photo:
            let frames = roll.photos.compactMap { photo in
                scene(of: photo).map { scene in
                    StoryFrame(id: photo.pictureID, caption: StoryCaption.joined(photo.caption, link: photo.link)) {
                        await StoryRendering.jpeg(of: scene)
                    }
                }
            }
            return frames.count == roll.count ? .pictures(frames) : nil
        }
    }

    private func scene(of photo: StoryRoll.Photo) -> StoryScene? {
        files[photo.id].map { StoryScene(back: .photo($0, part: photo.part, fits: photo.fits), art: photo.art, files: files(of: photo.art)) }
    }

    private var coverScene: StoryScene? {
        guard let file = cover?.jpegData(compressionQuality: 0.95) else { return nil }
        return StoryScene(back: .photo(file, part: nil, fits: false), art: board, files: files(of: board))
    }

    private func files(of art: StoryArt) -> [String: Data] { files.filter { art.photos.contains($0.key) } }

    /// What is on the table as a finished picture, to keep it.
    func picture() async -> Data? {
        crop.settle()
        let scene: StoryScene? = switch kind {
        case .game: coverScene
        case .text: StoryScene(back: .background(background), art: board, files: files(of: board))
        case .photo: roll.current.flatMap(scene(of:))
        }
        guard let scene else { return nil }
        return await StoryRendering.jpeg(of: scene)
    }
}

private extension GameRef {
    /// The game itself, without an invitation or a room.
    var plain: GameRef { GameRef(id: id, title: title, image: image, creator: creator) }

    func with(kind: GameShareKind? = nil, shot: Int? = nil, image: String? = nil) -> GameRef {
        GameRef(id: id, kind: kind ?? self.kind, version: version, room: room, shot: shot ?? self.shot, title: title,
                image: image ?? self.image, creator: creator)
    }
}
