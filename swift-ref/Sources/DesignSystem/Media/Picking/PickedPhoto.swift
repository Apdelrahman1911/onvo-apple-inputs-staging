import PhotosUI
import SwiftUI

/// A photo from the library, small enough to work with. Modern phones take pictures of
/// 48 megapixels, which would take 190 MB of memory at full size.
enum PickedPhoto {
    static func load(_ item: PhotosPickerItem) async -> UIImage? {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
        return decode(data)
    }

    static func decode(_ data: Data) -> UIImage? {
        guard let image = try? ImageDecoder.decode(data, for: .detail).image else { return nil }
        return image.images?.first ?? image
    }
}

extension View {
    /// Loads a picked photo, lets the member crop it and hands over the result.
    func cropsPickedPhoto(_ pick: Binding<PhotosPickerItem?>, aspect: CGFloat, targetWidth: CGFloat = 1080,
                          onComplete: @escaping (UIImage) -> Void) -> some View {
        modifier(PickedPhotoCrop(pick: pick, aspect: aspect, targetWidth: targetWidth, onComplete: onComplete))
    }
}

private struct PickedPhotoCrop: ViewModifier {
    @Binding var pick: PhotosPickerItem?
    let aspect: CGFloat
    let targetWidth: CGFloat
    let onComplete: (UIImage) -> Void
    @State private var candidate: CropCandidate?
    @State private var hasFailed = false

    func body(content: Content) -> some View {
        content
            .onChange(of: pick) { _, item in
                guard let item else { return }
                // Picking the same photo again must count as a change.
                pick = nil
                Task {
                    let image = await PickedPhoto.load(item)
                    candidate = image.map(CropCandidate.init)
                    hasFailed = image == nil
                }
            }
            .fullScreenCover(item: $candidate) { candidate in
                ImageCropper(image: candidate.image, aspect: aspect, targetWidth: targetWidth, onComplete: onComplete)
            }
            .alert(tr("media.pickFailed"), isPresented: $hasFailed) {
                Button(tr("common.close"), role: .cancel) {}
            }
    }
}
