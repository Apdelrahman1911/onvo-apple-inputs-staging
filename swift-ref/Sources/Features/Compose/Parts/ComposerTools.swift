import AVFoundation
import PhotosUI
import SwiftUI

/// What can be added to a post, floating above the keyboard. While something is attached the
/// buttons are gone, because a post carries one thing.
struct ComposerTools: View {
    enum Tool: CaseIterable { case photo, game, invite, catalog }

    /// Empty hides the buttons.
    let tools: [Tool]
    let space: PostLength.Space
    /// Who may see it, for a new post only.
    var audience: Binding<PostVisibility>?
    let onPick: (Tool) -> Void
    let onCamera: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.sm))
            : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        layout {
            if !tools.isEmpty {
                HStack(spacing: 2) { ForEach(tools, id: \.self, content: button) }
                    .padding(.horizontal, 6)
                    .glass(.regular, in: Capsule())
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(tr("feed.composer.attachments"))
                    .transition(.scale(scale: 0.9, anchor: .leading).combined(with: .opacity))
            }
            // In a column it would push the bar up over the whole page.
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if audience == nil { SpaceLeft(space: space) }
            if let audience { AudienceMenu(audience: audience) }
        }
        .frame(maxWidth: OnvoSize.readable, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            // Above the button, which needs the place in the row.
            if audience != nil { SpaceLeft(space: space).alignmentGuide(.top) { $0[.bottom] + OnvoSpacing.sm } }
        }
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.vertical, OnvoSpacing.sm)
        .frame(maxWidth: .infinity)
        .keepsKeyboard()
        .onvoAnimation(OnvoMotion.control, value: tools)
    }

    @ViewBuilder
    private func button(_ tool: Tool) -> some View {
        switch tool {
        case .photo: photo
        case .game: IconButton(.games, label: tr("feed.composer.shareGame"), size: 44) { onPick(.game) }
        case .invite: IconButton(.personPlus, label: tr("feed.composer.inviteToPlay"), size: 44) { onPick(.invite) }
        case .catalog: IconButton(.film, label: tr("media.catalog"), size: 44) { onPick(.catalog) }
        }
    }

    @ViewBuilder
    private var photo: some View {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            Menu {
                Button(action: onCamera) { Label(tr("feed.composer.takePhoto"), onvo: .camera) }
                Button { onPick(.photo) } label: { Label(tr("feed.composer.library"), onvo: .image) }
            } label: {
                Icon(.image, size: 24)
                    .foregroundStyle(OnvoColor.text)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(tr("replyModal.attach"))
        } else {
            IconButton(.image, label: tr("replyModal.attach"), size: 44) { onPick(.photo) }
        }
    }
}

extension View {
    /// The library and the camera of a composer. Both lead through the same crop.
    func picksPostPhoto(library: Binding<Bool>, camera: Binding<Bool>, onPhoto: @escaping (UIImage) -> Void) -> some View {
        modifier(PostPhotoPicking(library: library, camera: camera, onPhoto: onPhoto))
    }
}

private struct PostPhotoPicking: ViewModifier {
    @Binding var library: Bool
    @Binding var camera: Bool
    let onPhoto: (UIImage) -> Void
    @State private var pick: PhotosPickerItem?
    @State private var shot: CropCandidate?
    @State private var isDenied = false
    @State private var showsCamera = false
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $library, selection: $pick, matching: .images)
            .cropsPickedPhoto($pick, aspect: PostPhotoSize.aspect, targetWidth: PostPhotoSize.cropWidth, onComplete: onPhoto)
            .onChange(of: camera) { _, wanted in
                guard wanted else { return }
                camera = false
                Task { await openCamera() }
            }
            .background {
                // On views of their own: one view presents one thing at a time.
                Color.clear.fullScreenCover(isPresented: $showsCamera) {
                    CameraView { shot = $0.map(CropCandidate.init) }.ignoresSafeArea()
                }
                Color.clear.fullScreenCover(item: $shot) { shot in
                    ImageCropper(image: shot.image, aspect: PostPhotoSize.aspect, targetWidth: PostPhotoSize.cropWidth,
                                 onComplete: onPhoto)
                }
            }
            .alert(tr("stories.composer.cameraOffTitle"), isPresented: $isDenied) {
                Button(tr("media.openSettings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: {
                Text(tr("feed.composer.cameraOff"))
            }
    }

    private func openCamera() async {
        if await AVCaptureDevice.requestAccess(for: .video) { showsCamera = true } else { isDenied = true }
    }
}

/// The system's camera for one photo.
private struct CameraView: UIViewControllerRepresentable {
    /// Nil when nothing was taken.
    let onDone: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    private func finish(_ photo: UIImage?) {
        dismiss()
        guard let photo else { return }
        Task {
            // 48 megapixels are too much to crop smoothly, and to keep.
            let small = await Task.detached { photo.jpegData(compressionQuality: 0.95).flatMap(PickedPhoto.decode) }.value
            // The next cover can only open once the camera is gone.
            try? await Task.sleep(for: .milliseconds(450))
            onDone(small ?? photo)
        }
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (UIImage?) -> Void

        init(finish: @escaping (UIImage?) -> Void) { self.finish = finish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
    }
}
