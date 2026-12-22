import SwiftUI
import PhotosUI

/// Reusable "attach media" control for composers — the picker ("kit") is wired
/// now; the actual upload is centralized in `MediaUploader` and deferred until
/// the backend endpoint exists. Binds the picked `UIImage` so the composer can
/// upload + send `media_url`/`media_type` on submit.
struct MediaPickerField: View {
    @Binding var image: UIImage?
    @State private var pick: PhotosPickerItem?
    @State private var crop: CropCandidate?

    var body: some View {
        Group {
            if let image {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: 200).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
                    Button { self.image = nil; pick = nil } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3)
                            .foregroundStyle(.white, .black.opacity(0.5))
                    }
                    .padding(8)
                    .accessibilityLabel(tr("replyModal.removeMedia"))
                }
            } else {
                PhotosPicker(selection: $pick, matching: .any(of: [.images, .videos])) {
                    AttachLabel()
                }
            }
        }
        .onChange(of: pick) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                if let ui = UIImage(data: data) { crop = CropCandidate(image: ui) }  // image → crop; video unchanged
            }
        }
        .fullScreenCover(item: $crop) { c in
            ImageCropper(image: c.image, aspect: 4.0 / 5.0, targetWidth: 1080) { image = $0 }
        }
    }
}

/// Extracted so the picker's label closure doesn't capture the main-actor `tr`.
private struct AttachLabel: View {
    var body: some View {
        Label(tr("replyModal.attach"), systemImage: "photo.badge.plus")
            .font(.subheadline).foregroundStyle(OnvoColor.brand)
    }
}

/// Icon-only "attach media" button for a composer's keyboard accessory bar — the
/// same pick → crop flow as `MediaPickerField`, just a tappable glyph above the
/// keyboard. The attached image renders inline via `MediaPreview`.
struct MediaPickerButton: View {
    @Binding var image: UIImage?
    @State private var pick: PhotosPickerItem?
    @State private var crop: CropCandidate?

    var body: some View {
        PhotosPicker(selection: $pick, matching: .any(of: [.images, .videos])) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 22))
                .foregroundStyle(OnvoColor.brand)
        }
        .onChange(of: pick) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                if let ui = UIImage(data: data) { crop = CropCandidate(image: ui) }
            }
        }
        .fullScreenCover(item: $crop) { c in
            ImageCropper(image: c.image, aspect: 4.0 / 5.0, targetWidth: 1080) { image = $0 }
        }
        .accessibilityLabel(tr("replyModal.attach"))
    }
}

/// Compact attached-image preview shown inline in a composer body (with remove).
struct MediaPreview: View {
    @Binding var image: UIImage?

    var body: some View {
        if let image {
            ZStack(alignment: .topTrailing) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 180).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
                Button { self.image = nil } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3)
                        .foregroundStyle(.white, .black.opacity(0.5))
                }
                .padding(8)
                .accessibilityLabel(tr("replyModal.removeMedia"))
            }
        }
    }
}
