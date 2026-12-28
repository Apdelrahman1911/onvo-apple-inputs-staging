import SwiftUI

/// Where a new story begins: a photo, or something to make one from. Nothing opens here by itself, and no
/// photo of this phone is on the page: they are in the picker of the system, and the app gets what is chosen there.
struct StoryStartPage: View {
    let pickPhotos: () -> Void
    let write: () -> Void
    let pickGame: () -> Void
    let openCamera: () -> Void

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            tile(tr("stories.composer.photo"), background: .ocean, height: 300, action: pickPhotos) { Icon(.image, filled: true, size: 44) }
            HStack(spacing: OnvoSpacing.md) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    tile(tr("stories.editor.camera"), background: .night, action: openCamera) { Icon(.camera, filled: true, size: 30) }
                }
                tile(tr("stories.composer.text"), background: .candy, action: write) {
                    Text(verbatim: "Aa").font(Font(StoryType.font(.classic, size: 32) as CTFont))
                }
                tile(tr("stories.composer.game"), background: .lemon, action: pickGame) { Icon(.games, filled: true, size: 32) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.sm)
        .readableWidth()
    }

    private func tile(_ title: String, background: StoryBackground, height: CGFloat = 156, action: @escaping () -> Void,
                      @ViewBuilder picture: () -> some View) -> some View {
        Button {
            Haptics.play(.tap)
            action()
        } label: {
            VStack(spacing: OnvoSpacing.sm) {
                picture().frame(minHeight: 38)
                Text(title).onvoLabelFont(.label, weight: .semibold)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: height)
            .background { StoryGradient(background) }
            .clipShape(RoundedRectangle.onvo(OnvoRadius.xxl))
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(title)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}
