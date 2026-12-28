import SwiftUI

/// What the post will carry, close to how the feed is going to show it, with a button to take
/// it off again.
struct AttachmentPreview: View {
    let attachment: ComposerAttachment
    /// From 0 to 1 while the photo is on its way.
    var progress: Double?
    /// Tapping the card of a game chooses another one.
    var onChangeGame: () -> Void = {}
    let onRemove: () -> Void

    var body: some View {
        content.transition(.scale(scale: 0.96).combined(with: .opacity))
    }

    @ViewBuilder
    private var content: some View {
        switch attachment {
        case .photo(let photo):
            DraftPhoto(photo: photo, progress: progress)
                .overlay(alignment: .topTrailing) {
                    if progress == nil { remove(.onArt) }
                }
        case .game(let game):
            Button(action: onChangeGame) { DraftGameCard(game: game) }
                .buttonStyle(.pressable)
                .accessibilityHint(tr("feed.composer.changeGame"))
                .overlay(alignment: .topTrailing) { remove(.onArt) }
                .frame(maxWidth: 420)
        case .catalog(let pick):
            HStack(spacing: 0) {
                CatalogPickRow(pick: pick).padding(.vertical, 10).padding(.leading, 10)
                remove(.plain)
            }
            .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
        }
    }

    private func remove(_ surface: IconButton.Surface) -> some View {
        IconButton(.close, label: tr("replyModal.removeMedia"), surface: surface, size: 32, action: onRemove)
            .padding(4)
    }
}

private struct DraftPhoto: View {
    let photo: UIImage
    let progress: Double?

    var body: some View {
        Image(uiImage: photo)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 320)
            .overlay {
                if let progress { AttachmentProgress(value: progress).transition(.opacity) }
            }
            .onvoCorners(OnvoRadius.xl)
            .artEdge(OnvoRadius.xl)
            .onvoAnimation(OnvoMotion.fade, value: progress == nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr(progress == nil ? "media.photo" : "feed.composer.uploading"))
    }
}

private struct AttachmentProgress: View {
    let value: Double

    var body: some View {
        ZStack {
            Color.black.opacity(0.46)
            Circle()
                .stroke(.white.opacity(0.28), lineWidth: 4)
                .frame(width: 48, height: 48)
            Circle()
                // Something is there from the start: the first bytes take the longest.
                .trim(from: 0, to: max(0.04, value))
                .stroke(OnvoColor.lemon, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 48, height: 48)
                .onvoAnimation(value: value)
        }
    }
}

/// A game, an invitation or a room before it is posted. It shows the snapshot that will be
/// sent, without live seats or a Play button.
private struct DraftGameCard: View {
    let game: GameRef

    var body: some View {
        Color.clear
            .aspectRatio(MeltingArt.wide, contentMode: .fit)
            .overlay { MeltingArt(game.image, title: game.title ?? game.id, aspect: MeltingArt.wide, start: 0.46) }
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: OnvoSpacing.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let kind { FactPill(kind.icon, kind.title, surface: .onArt).padding(.bottom, 4) }
                        Text(verbatim: game.title ?? game.id).onvoFont(.title2).lineLimit(2)
                        if let creator = game.creator {
                            Text(verbatim: OnvoFormat.leftToRight("@" + creator))
                                .onvoFont(.meta)
                                .foregroundStyle(.white.opacity(0.8))
                                .lineLimit(1)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The whole card is the button. This only says so.
                    Icon(.refresh, size: 18).frame(width: 38, height: 38).glass(.clear, in: Circle())
                }
                .padding(OnvoSpacing.lg)
            }
            .foregroundStyle(.white)
            .onvoCorners(OnvoRadius.xxl)
            .artEdge(OnvoRadius.xxl)
            .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([kind?.title, tr("feed.a11y.game", ["title": game.title ?? game.id])].compactMap { $0 }.joined(separator: ", "))
    }

    private var kind: (icon: OnvoIcon, title: String)? {
        switch game.kind {
        case .game: nil
        case .invite: (.personPlus, tr("invite.as.play"))
        case .room: (.door, tr("invite.as.room"))
        }
    }
}
