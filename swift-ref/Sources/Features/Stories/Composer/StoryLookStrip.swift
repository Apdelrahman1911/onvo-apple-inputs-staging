import SwiftUI
import UIKit

/// What stands behind the story: the colors of its picture, the covers of a game, or a background.
struct StoryLookStrip: View {
    @Bindable var model: StoryComposerModel
    /// The pictures of the chosen game.
    let covers: [String]
    let pickPhoto: () -> Void
    @State private var thumbs: [StoryLook: UIImage] = [:]

    private static let size = CGSize(width: 58, height: 80)

    private var source: UIImage? { model.kind == .photo ? model.photo : model.cover }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    if model.kind == .text { backgrounds } else {
                        if model.kind == .game, covers.count > 1 {
                            shots
                            Capsule().fill(.white.opacity(0.24)).frame(width: 2, height: 44)
                        }
                        looks
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
            }
            .onAppear { reader.scrollTo(model.art.look, anchor: .center) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .task(id: source.map(ObjectIdentifier.init)) { await makeThumbs() }
    }

    private var looks: some View {
        ForEach(StoryLook.allCases) { look in
            cell(tr("stories.editor.look." + look.rawValue), isOn: model.art.look == look) { model.art.look = look } picture: {
                if let thumb = thumbs[look] { Image(uiImage: thumb).resizable().scaledToFill() } else { Color.white.opacity(0.12) }
            }
            .id(look)
        }
    }

    private var shots: some View {
        ForEach(Array(covers.prefix(8).enumerated()), id: \.offset) { index, address in
            cell(tr("stories.composer.screenshot", ["n": index + 1]), isOn: model.game?.shot == index) {
                model.use(shot: index, picture: address)
            } picture: { RemoteImage(address) }
        }
    }

    @ViewBuilder
    private var backgrounds: some View {
        cell(tr("stories.composer.photo"), isOn: false, choose: pickPhoto) {
            Color.white.opacity(0.14).overlay { Icon(.image, size: 24) }
        }
        ForEach(StoryBackground.allCases) { background in
            cell(tr("stories.composer.background." + background.rawValue), isOn: model.background == background) {
                model.background = background
            } picture: { StoryGradient(background) }
        }
    }

    private func cell(_ name: String, isOn: Bool, choose: @escaping () -> Void, @ViewBuilder picture: () -> some View) -> some View {
        Button {
            Haptics.play(.select)
            withOnvoAnimation(OnvoMotion.fade, choose)
        } label: {
            VStack(spacing: 5) {
                picture()
                    .frame(width: Self.size.width, height: Self.size.height)
                    .clipShape(RoundedRectangle.onvo(OnvoRadius.md))
                    .overlay { RoundedRectangle.onvo(OnvoRadius.md).strokeBorder(isOn ? .white : .clear, lineWidth: 2.5) }
                Text(name).onvoLabelFont(.caption, weight: isOn ? .bold : .medium).foregroundStyle(.white.opacity(isOn ? 1 : 0.7)).lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: Self.size.width)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// One small copy, colored in every way.
    private func makeThumbs() async {
        guard model.kind != .text, let source else { return thumbs = [:] }
        let made = await Task.detached(priority: .userInitiated) { () -> [StoryLook: UIImage] in
            let scale = 220 / max(1, min(source.size.width, source.size.height))
            guard let small = source.preparingThumbnail(of: CGSize(width: source.size.width * scale, height: source.size.height * scale))
            else { return [:] }
            return Dictionary(uniqueKeysWithValues: StoryLook.allCases.map { ($0, StoryLooks.apply($0, to: small, blocks: 14)) })
        }.value
        if !Task.isCancelled { thumbs = made }
    }
}
