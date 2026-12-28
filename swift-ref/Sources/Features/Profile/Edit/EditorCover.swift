import PhotosUI
import SwiftUI

/// The top of the profile as others will see it, with the unsaved changes. Tapping the art or
/// the face changes it.
struct EditorCover: View {
    let model: ProfileEditorModel
    @Binding var draft: ProfileDraft
    let user: SettingsInfo.User

    @Environment(GameChoices.self) private var choices
    @Environment(Relationships.self) private var people
    @Environment(AppModel.self) private var app
    @State private var photoPick: PhotosPickerItem?
    @State private var coverPick: PhotosPickerItem?
    @State private var picksPhoto = false
    @State private var picksCover = false
    @State private var showsCamera = false
    @State private var taken: CropCandidate?

    private var name: String { draft.displayName.isEmpty ? user.username ?? "" : draft.displayName }
    private var games: [Game] { model.games.value ?? [] }
    /// Its art is the cover. There can be more pins after it.
    private var pinned: Game? { choices.pinned(among: games).first }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                band
                VStack(spacing: 10) {
                    face
                    VStack(spacing: 2) {
                        Text(verbatim: name).onvoFont(.title).foregroundStyle(OnvoColor.text).lineLimit(1)
                        HStack(spacing: 6) {
                            Text(verbatim: OnvoFormat.leftToRight("@\(user.username ?? "")")).onvoFont(.label)
                                .foregroundStyle(OnvoColor.glowText)
                            if draft.showCountry, let country = OnvoCountry.byCode[user.country?.uppercased() ?? ""] {
                                CountryFlag(country)
                            }
                        }
                        .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.top, -64)
                .padding(.bottom, OnvoSpacing.xl)
            }
            .background { colors }
            problems
            coverChoice.padding(OnvoSpacing.page)
        }
        .photosPicker(isPresented: $picksPhoto, selection: $photoPick, matching: .images)
        .cropsPickedPhoto($photoPick, aspect: 1, targetWidth: UploadsAPI.Kind.avatar.maxPixels) { image in
            Task { await model.use(image, as: .avatar) }
        }
        .background {
            // Each needs a view of its own, or the second one replaces the first.
            Color.clear
                .photosPicker(isPresented: $picksCover, selection: $coverPick, matching: .images)
                .cropsPickedPhoto($coverPick, aspect: 10 / 3, targetWidth: 1920) { image in
                    Task { await model.use(image, as: .cover) }
                }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            ProfileCamera { taken = CropCandidate(image: $0) }.ignoresSafeArea()
        }
        .fullScreenCover(item: $taken) { photo in
            ImageCropper(image: photo.image, aspect: 1, targetWidth: UploadsAPI.Kind.avatar.maxPixels) { image in
                Task { await model.use(image, as: .avatar) }
            }
        }
    }

    // MARK: Art

    private var band: some View {
        Button { picksCover = true } label: {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .overlay { art }
                .clipped()
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0.4), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
        .overlay(alignment: .topTrailing) {
            let isUploading = model.uploads.contains(.cover)
            OnvoButton(tr(isUploading ? "editProfile.cover.uploading" : model.hasCoverPhoto ? "editProfile.cover.change" : "editProfile.cover.upload"),
                       icon: .imagePlus, kind: .glass, size: .small, isLoading: isUploading) { picksCover = true }
                .padding(OnvoSpacing.md)
        }
        .disabled(model.uploads.contains(.cover))
    }

    @ViewBuilder
    private var art: some View {
        switch draft.header {
        case .none: EmptyView()
        case .image:
            if let cover = model.cover {
                Image(uiImage: cover).resizable().scaledToFill()
            } else if let address = user.headerUrl {
                RemoteImage(address)
            }
        case .game:
            if let image = pinned?.images.first { RemoteImage(image) }
        }
    }

    /// The colors that the whole header gets: of the art, or none.
    private var colors: some View {
        ZStack {
            OnvoColor.card
            switch draft.header {
            case .image where model.cover != nil: ArtColors(address: nil, image: model.cover)
            case .image where user.headerUrl != nil: ArtColors(address: user.headerUrl)
            case .game where pinned?.images.first != nil: ArtColors(address: pinned?.images.first)
            default: EmptyView()
            }
        }
        .onvoAnimation(OnvoMotion.fade, value: draft.header)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 34, bottomTrailingRadius: 34, style: .continuous))
    }

    // MARK: Face

    private var face: some View {
        let size: CGFloat = draft.smallAvatar ? 84 : 118
        return Menu {
            Button { picksPhoto = true } label: { Label(tr("editProfile.photo.choose"), onvo: .image) }
            if ProfileCamera.isAvailable {
                Button { showsCamera = true } label: { Label(tr("editProfile.photo.take"), onvo: .camera) }
            }
            if model.hasPhoto {
                DangerButton(tr("editProfile.photo.remove"), onvo: .trash) { model.removePhoto() }
            }
        } label: {
            Group {
                if let avatar = model.avatar {
                    Image(uiImage: avatar).resizable().scaledToFill().frame(width: size, height: size).clipShape(AvatarShape(user.avatarUrl))
                } else {
                    Avatar(url: draft.photo == .removed ? nil : user.avatarUrl, name: name, size: size)
                }
            }
            .overlay { if model.uploads.contains(.avatar) { ProgressView().tint(.white).controlSize(.large) } }
            .overlay(alignment: .bottomTrailing) {
                Icon(.camera, filled: true, size: 16)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.canvas)
                    .frame(width: 30, height: 30)
                    .background(OnvoColor.text, in: Circle())
                    .overlay(Circle().strokeBorder(OnvoColor.sheet, lineWidth: 2))
            }
            .onvoAnimation(OnvoMotion.control, value: size)
        }
        .disabled(model.uploads.contains(.avatar))
        .accessibilityLabel(tr("settings.profileForm.changePhoto"))
    }

    @ViewBuilder
    private var problems: some View {
        if case .upload = model.failure {
            VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                Hint(tr("settings.profileForm.uploadError"), icon: .alert, tone: .danger)
                Hint(tr("editProfile.photo.rule"))
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.top, OnvoSpacing.md)
        }
    }

    // MARK: What stands there

    private var coverChoice: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("editProfile.cover"))
            SegmentedPills(selection: header, choices: [
                Choice(.none, tr("editProfile.cover.none")),
                Choice(.game, tr("editProfile.cover.game")),
                Choice(.image, tr("editProfile.cover.photo")),
            ], fullWidth: true, label: tr("editProfile.cover"))
            if draft.header == .game { gameChoice }
        }
    }

    private var header: Binding<ProfileHeader> {
        Binding(get: { draft.header }, set: { next in
            if next == .image, !model.hasCoverPhoto { picksCover = true } else { draft.header = next }
        })
    }

    @ViewBuilder
    private var gameChoice: some View {
        switch model.games {
        case .idle, .loading: SkeletonBox().frame(height: 72).skeleton()
        case .failed:
            OnvoButton(tr("editProfile.cover.gamesError"), icon: .refresh, kind: .secondary, size: .small) { await model.loadGames() }
        case .loaded(let games) where games.isEmpty: Hint(tr("editProfile.cover.noGames"))
        case .loaded(let games):
            Hint(tr("editProfile.cover.pick"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: OnvoSpacing.md) {
                    ForEach(games) { choice($0) }
                }
                .padding(2)
            }
        }
    }

    private func choice(_ game: Game) -> some View {
        let isOn = game.id == pinned?.id
        return Button { pin(game) } label: {
            VStack(alignment: .leading, spacing: 6) {
                CoverImage(game.cover, title: game.title, radius: OnvoRadius.lg)
                    .overlay {
                        if isOn { RoundedRectangle.onvo(OnvoRadius.lg).strokeBorder(OnvoColor.ring, lineWidth: 2.5) }
                    }
                Text(verbatim: game.title).onvoFont(.caption, weight: .semibold).foregroundStyle(OnvoColor.text).lineLimit(1)
            }
            .frame(width: 124)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(game.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Takes effect at once, also when the editor is cancelled. The text above the games says so.
    private func pin(_ game: Game) {
        guard game.id != pinned?.id else { return }
        Haptics.play(.select)
        Task {
            if await choices.setPinned(true, game: game) == nil {
                people.ownProfileChanged()
            } else {
                app.toasts.error(tr("editProfile.cover.pinError"))
            }
        }
    }
}
