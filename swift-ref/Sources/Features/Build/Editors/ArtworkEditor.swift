import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The cover and up to seven screenshots. Dragging changes the order, and the menu of each
/// picture does the same without dragging.
struct ArtworkEditor: View {
    let model: ProjectModel
    @State private var isPicking = false
    @State private var isImporting = false
    @State private var picked: [PhotosPickerItem] = []
    /// The picture that the next one takes the place of.
    @State private var replaced: Artwork.ID?
    @State private var isReading = false
    @State private var reading: Task<Void, Never>?
    @State private var problem: String?
    @State private var undo: [Artwork]?
    @State private var target: Artwork.ID?
    @State private var viewer: MediaViewerRequest?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ProjectEditor(title: tr("studio.section.artwork"), model: model, check: { !isReading }) {
            header
            if let cover = art.first {
                tile(cover, index: 0, radius: OnvoRadius.xxl)
            } else {
                addCover
            }
            if !art.isEmpty { screenshots }
        }
        .photosPicker(isPresented: $isPicking, selection: $picked, maxSelectionCount: replaced == nil ? max(free, 1) : 1,
                      selectionBehavior: .ordered, matching: .images)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.image], allowsMultipleSelection: replaced == nil) { result in
            guard let urls = try? result.get(), !urls.isEmpty else { return }
            reading = Task { await add { try await ArtworkImport.files(urls) } }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            // Picking the same photo again must count as a change.
            picked = []
            reading = Task { await add { try await ArtworkImport.photos(items) } }
        }
        .mediaViewer($viewer)
        // A picture that is ready after the editor was closed would change a page nobody edits.
        .onDisappear { reading?.cancel() }
        .onvoAnimation(value: art)
        .onvoAnimation(value: problem)
    }

    private var art: [Artwork] { model.edits?.artwork ?? [] }
    private var limit: Int { model.project?.galleryLimit ?? GameLimits.images }
    private var free: Int { limit - art.count }
    private var title: String { model.form.map(StudioText.title) ?? "" }

    // MARK: Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Text(tr("studio.art.note")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            HStack {
                Text(verbatim: OnvoFormat.leftToRight("\(art.count) / \(limit)")).monospacedDigit()
                Text(tr("studio.art.best", ["size": OnvoFormat.leftToRight("1600 × 900")]))
                Spacer()
                if undo != nil {
                    OnvoButton(tr("studio.art.undo"), icon: .undo, kind: .secondary, size: .small) {
                        guard let before = undo else { return }
                        undo = nil
                        model.edit { $0.artwork = before }
                    }
                }
            }
            .onvoFont(.meta)
            .foregroundStyle(OnvoColor.textSecondary)
            if isReading { Hint(tr("studio.art.checking"), icon: .image) }
            if let problem { Hint(problem, icon: .alert, tone: .danger) }
        }
    }

    private var addCover: some View {
        addMenu {
            VStack(spacing: OnvoSpacing.sm) {
                Icon(.imagePlus, size: 32)
                Text(tr("studio.art.addCover")).onvoFont(.headline)
                Text(tr("studio.art.cover.note")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).multilineTextAlignment(.center)
            }
            .foregroundStyle(OnvoColor.text)
            .padding(OnvoSpacing.lg)
            .frame(maxWidth: .infinity, minHeight: 200)
            .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xxl))
        }
    }

    private var screenshots: some View {
        EditorPart(title: tr("studio.art.screenshots"), note: tr("studio.art.screenshots.note")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 148), spacing: OnvoSpacing.md)],
                      spacing: OnvoSpacing.md) {
                ForEach(Array(art.enumerated().dropFirst()), id: \.element.id) { index, picture in
                    tile(picture, index: index, radius: OnvoRadius.lg)
                }
                if free > 0 {
                    addMenu {
                        VStack(spacing: 6) {
                            Icon(.plus, size: 24)
                            Text(tr("studio.art.add")).onvoFont(.meta, weight: .semibold)
                        }
                        .foregroundStyle(OnvoColor.text)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .frame(minHeight: 84)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
                    }
                }
            }
        }
    }

    private func addMenu(@ViewBuilder label: () -> some View) -> some View {
        Menu { sources(replacing: nil) } label: { label() }.disabled(isReading)
    }

    @ViewBuilder
    private func sources(replacing id: Artwork.ID?) -> some View {
        Button {
            replaced = id
            isPicking = true
        } label: { Label(tr("studio.art.fromPhotos"), onvo: .image) }
        Button {
            replaced = id
            isImporting = true
        } label: { Label(tr("studio.art.fromFiles"), onvo: .folder) }
    }

    // MARK: One picture

    private func tile(_ picture: Artwork, index: Int, radius: CGFloat) -> some View {
        Menu { actions(picture, index: index) } label: {
            ArtworkImage(art: picture, title: title, file: file(of: picture))
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    if index == 0 { FactPill(nil, tr("studio.art.cover"), surface: .onArt).padding(OnvoSpacing.md) }
                }
                .overlay(alignment: .bottomTrailing) {
                    Icon(.more, size: 18)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(.black.opacity(0.62), in: Circle())
                        .padding(OnvoSpacing.sm)
                }
                .onvoCorners(radius)
                .artEdge(radius)
                .overlay { if target == picture.id { RoundedRectangle.onvo(radius).strokeBorder(OnvoColor.ring, lineWidth: 3) } }
                .contentShape(RoundedRectangle.onvo(radius))
        }
        .accessibilityLabel(index == 0 ? tr("studio.art.cover") : tr("studio.art.screenshot", ["number": index]))
        .draggable(picture.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap(UUID.init(uuidString:)), let from = art.firstIndex(where: { $0.id == id }) else { return false }
            move(from, to: index)
            return true
        } isTargeted: { isOver in
            if isOver { target = picture.id } else if target == picture.id { target = nil }
        }
    }

    @ViewBuilder
    private func actions(_ picture: Artwork, index: Int) -> some View {
        Button { view(picture) } label: { Label(tr("studio.art.view"), onvo: .expand) }
        if index > 0 {
            Button { move(index, to: 0) } label: { Label(tr("studio.art.makeCover"), onvo: .star) }
            Button { move(index, to: index - 1) } label: { Label(tr("studio.art.earlier"), onvo: .arrowUp) }
        }
        if index < art.count - 1 {
            Button { move(index, to: index + 1) } label: { Label(tr("studio.art.later"), onvo: .arrowDown) }
        }
        Menu { sources(replacing: picture.id) } label: { Label(tr("studio.art.replace"), onvo: .refresh) }
        DangerButton(tr("studio.art.remove"), onvo: .trash) {
            change { $0.removeAll { $0.id == picture.id } }
            AccessibilityNotification.Announcement(tr("studio.art.removed")).post()
        }
    }

    private func file(of picture: Artwork) -> URL? {
        guard case .picked(let name) = picture.source else { return nil }
        return model.board.store.picture(name, of: model.id)
    }

    // MARK: Changes

    /// Every change can be taken back once. The files of removed pictures stay until then.
    private func change(_ edit: (inout [Artwork]) -> Void) {
        let before = art
        problem = nil
        model.edit { edit(&$0.artwork) }
        if art != before { undo = before }
    }

    private func move(_ from: Int, to index: Int) {
        guard from != index, art.indices.contains(from), art.indices.contains(index) else { return }
        Haptics.play(.select)
        change { $0.insert($0.remove(at: from), at: index) }
    }

    private func add(_ read: () async throws -> [Data]) async {
        let place = replaced
        replaced = nil
        problem = nil
        isReading = true
        defer { isReading = false }
        do {
            let pictures = try await read()
            guard place != nil || pictures.count <= free else { return problem = tr("studio.art.error.count") }
            var added: [Artwork] = []
            for data in pictures { added.append(Artwork(source: .picked(try await model.board.store.add(picture: data, to: model.id)))) }
            guard !Task.isCancelled else { return }
            change { art in
                if let place, let index = art.firstIndex(where: { $0.id == place }), let first = added.first {
                    art[index] = first
                } else {
                    art += added
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            problem = tr("studio.art.error.open")
        }
    }

    private func view(_ picture: Artwork) {
        let items = art.enumerated().compactMap { index, art -> MediaItem? in
            let label = index == 0 ? tr("studio.art.cover") : tr("studio.art.screenshot", ["number": index])
            if let address = art.address { return MediaItem(address, id: art.id.uuidString, label: label) }
            // The viewer reads addresses. A picture on this phone becomes one, only the one that was tapped.
            guard art.id == picture.id, let file = file(of: art), let data = try? Data(contentsOf: file) else { return nil }
            return MediaItem("data:image/jpeg;base64," + data.base64EncodedString(), id: art.id.uuidString, label: label)
        }
        viewer = MediaViewerRequest(items, start: picture.id.uuidString)
    }
}

#if DEBUG
#Preview("Artwork") {
    Color.clear.sheet(isPresented: .constant(true)) { ArtworkEditor(model: ProjectSamples.model) }.previewsApp()
}
#Preview("Arabic, large") {
    Color.clear.sheet(isPresented: .constant(true)) { ArtworkEditor(model: ProjectSamples.model) }
        .previewsApp().environment(\.layoutDirection, .rightToLeft).environment(\.dynamicTypeSize, .accessibility3)
}
#endif
