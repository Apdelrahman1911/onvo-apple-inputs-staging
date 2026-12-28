import SwiftUI
import UIKit

/// The photos of a new story in the order they will play. A tap puts one on the table, a hold lifts
/// it to another place.
struct StoryPhotoStrip: View {
    let model: StoryComposerModel
    /// How many more there is room for.
    let room: Int
    let pickPhotos: () -> Void
    let openCamera: () -> Void
    @State private var lifted: Lifted?
    @Environment(\.layoutDirection) private var direction

    private struct Lifted: Equatable {
        let id: String
        /// Where the finger is on the thumbnail.
        let grip: CGFloat
        var left: CGFloat
    }

    private var photos: [StoryRoll.Photo] { model.roll.photos }
    private var strip: StoryStrip { StoryStrip(count: photos.count, isRightToLeft: direction == .rightToLeft) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: StoryStrip.spacing) {
                    places.overlay { thumbs }.overlay { StoryStripTouches(perform: touched).accessibilityHidden(true) }
                    if room > 0 { more }
                }
                .padding(.vertical, OnvoSpacing.sm)
            }
            .scrollClipDisabled()
            .onChange(of: model.roll.selected) { _, id in
                // A finger that carries something moves the row itself.
                guard let id, lifted == nil else { return }
                withOnvoAnimation { reader.scrollTo(Place(photo: id)) }
            }
        }
        .onvoAnimation(OnvoMotion.control, value: photos.count)
    }

    // MARK: The row

    private struct Place: Hashable { let photo: String }

    /// Only holds the room: the thumbnails above have to follow a finger, which a stack does not let them.
    private var places: some View {
        HStack(spacing: StoryStrip.spacing) {
            ForEach(photos) { photo in
                Color.clear.frame(width: StoryStrip.thumb.width, height: StoryStrip.thumb.height).id(Place(photo: photo.id))
            }
        }
    }

    private var thumbs: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                let isLifted = lifted?.id == photo.id
                StoryThumb(photo: photo, image: model.thumbs[photo.id], number: photos.count > 1 ? index + 1 : nil,
                           isSelected: photo.id == model.roll.selected, isLoading: model.loading.contains(photo.id))
                    .scaleEffect(isLifted ? 1.08 : 1)
                    .shadow(color: .black.opacity(isLifted ? 0.4 : 0), radius: 12, y: 6)
                    .offset(x: isLifted ? lifted?.left ?? 0 : strip.left(of: index))
                    // The others step aside. The one in the hand is where the finger is.
                    .animation(isLifted || UIAccessibility.isReduceMotionEnabled ? nil : OnvoMotion.control, value: index)
                    .zIndex(isLifted ? 1 : 0)
                    .transition(.opacity)
                    .modifier(StoryThumbSpeech(photo: photo, place: index, model: model))
            }
        }
        .frame(width: strip.width, height: StoryStrip.thumb.height, alignment: .topLeading)
        // Everything in here is measured from the left.
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var more: some View {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            Menu {
                Button(action: pickPhotos) { Label(tr("stories.composer.library"), onvo: .image) }
                Button(action: openCamera) { Label(tr("stories.composer.camera"), onvo: .camera) }
            } label: { plus }
                .accessibilityLabel(tr("stories.composer.addPhotos"))
        } else {
            Button(action: pickPhotos) { plus }
                .buttonStyle(.pressable)
                .accessibilityLabel(tr("stories.composer.addPhotos"))
        }
    }

    private var plus: some View {
        Icon(.plus, size: 22)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(OnvoColor.text)
            .frame(width: StoryStrip.thumb.width, height: StoryStrip.thumb.height)
            .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.md))
            .contentShape(Rectangle())
    }

    // MARK: Touches

    private func touched(_ touch: StoryStripTouches.Touch) {
        switch touch {
        case .tapped(let x):
            guard let photo = photo(at: x), photo.id != model.roll.selected else { return }
            Haptics.play(.select)
            withOnvoAnimation(OnvoMotion.control) { model.select(photo.id) }
        case .lifted(let x):
            guard photos.count > 1, let photo = photo(at: x) else { return }
            Haptics.play(.thud)
            let left = strip.left(of: strip.place(at: x))
            withOnvoAnimation(OnvoMotion.control) {
                lifted = Lifted(id: photo.id, grip: x - left, left: left)
                model.select(photo.id)
            }
        case .moved(let x):
            // It can be gone, when it did not load.
            guard var next = lifted, let index = model.roll.index(of: next.id) else { return }
            next.left = strip.held(at: x - next.grip)
            lifted = next
            let place = strip.place(at: next.left + StoryStrip.thumb.width / 2)
            guard place != index else { return }
            Haptics.play(.select)
            model.move(next.id, to: place)
        case .dropped:
            withOnvoAnimation(OnvoMotion.control) { lifted = nil }
        }
    }

    private func photo(at x: CGFloat) -> StoryRoll.Photo? {
        photos.isEmpty ? nil : photos[strip.place(at: x)]
    }
}

/// One photo as it is framed.
private struct StoryThumb: View {
    let photo: StoryRoll.Photo
    let image: UIImage?
    /// Nil while there is only one.
    let number: Int?
    let isSelected: Bool
    let isLoading: Bool

    private var size: CGSize { StoryStrip.thumb }

    var body: some View {
        picture
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle.onvo(OnvoRadius.md))
            .artEdge(OnvoRadius.md)
            .overlay {
                RoundedRectangle.onvo(OnvoRadius.md).strokeBorder(isSelected ? OnvoColor.ring : .clear, lineWidth: 2.5)
            }
            .overlay(alignment: .topLeading) { mark.padding(5) }
            // It is as large as the row allows.
            .dynamicTypeSize(...DynamicTypeSize.large)
    }

    @ViewBuilder
    private var picture: some View {
        if let image {
            if photo.fits {
                Color.black.overlay { Image(uiImage: image).resizable().scaledToFit() }
            } else if let part = photo.part, part.width > 0, part.height > 0 {
                let whole = CGSize(width: size.width / part.width, height: size.height / part.height)
                Image(uiImage: image).resizable()
                    .frame(width: whole.width, height: whole.height)
                    .offset(x: -part.minX * whole.width, y: -part.minY * whole.height)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
            } else {
                Color.black.overlay { Image(uiImage: image).resizable().scaledToFill() }
            }
        } else {
            OnvoColor.fill.overlay { if isLoading { ProgressView() } }
        }
    }

    /// Its place, or that there is too much written on it.
    @ViewBuilder
    private var mark: some View {
        if photo.left < 0 {
            Icon(.alert, filled: true, size: 18).foregroundStyle(OnvoColor.danger).background(.white, in: Circle().inset(by: 3))
        } else if let number {
            Text(verbatim: "\(number)")
                .onvoLabelFont(.caption, weight: .bold)
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(minWidth: 18, minHeight: 18)
                .background(.black.opacity(0.6), in: Capsule())
        }
    }
}

/// What VoiceOver says and does with a photo, because it can not hold and drag.
private struct StoryThumbSpeech: ViewModifier {
    let photo: StoryRoll.Photo
    let place: Int
    let model: StoryComposerModel

    private var total: Int { model.roll.count }

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel(position(place))
            .accessibilityValue(value)
            .accessibilityAddTraits(photo.id == model.roll.selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.select(photo.id) }
            .accessibilityActions {
                if place > 0 { Button(tr("stories.composer.moveEarlier")) { move(to: place - 1) } }
                if place < total - 1 { Button(tr("stories.composer.moveLater")) { move(to: place + 1) } }
                Button(tr("stories.composer.removePhoto")) { model.remove(photo.id) }
            }
    }

    private var value: String {
        if model.loading.contains(photo.id) { return tr("stories.composer.photoLoading") }
        return photo.left < 0 ? tr("stories.composer.tooLong") : photo.caption
    }

    private func position(_ place: Int) -> String { tr("stories.composer.photoPosition", ["n": place + 1, "total": total]) }

    private func move(to place: Int) {
        withOnvoAnimation(OnvoMotion.control) { model.move(photo.id, to: place) }
        UIAccessibility.post(notification: .announcement, argument: position(place))
    }
}
