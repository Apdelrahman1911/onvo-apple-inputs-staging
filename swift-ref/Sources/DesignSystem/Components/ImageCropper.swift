import SwiftUI
import UIKit

/// A native pan + zoom image cropper to a fixed aspect — square for avatars, 9:16
/// for stories, 4:5 for post media. WYSIWYG: what's inside the frame is rendered
/// to a `UIImage` via `ImageRenderer` (no third-party lib).
struct ImageCropper: View {
    let image: UIImage
    /// Crop aspect = width / height (1 = square, 9/16 = portrait story).
    var aspect: CGFloat = 1
    /// Output width in px; height follows the aspect.
    var targetWidth: CGFloat = 1080
    let onComplete: (UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            let frame = cropFrame(in: geo.size)
            ZStack {
                Color.black.ignoresSafeArea()
                framed(frame)
                    .frame(width: frame.width, height: frame.height)
                    .clipShape(cropShape(frame))
                    .overlay(cropShape(frame).strokeBorder(.white.opacity(0.85), lineWidth: 2))
                    .contentShape(Rectangle())
                    .gesture(
                        SimultaneousGesture(
                            MagnifyGesture()
                                .onChanged { scale = max(1, min(5, lastScale * $0.magnification)) }
                                .onEnded { _ in lastScale = scale; withAnimation(.easeOut(duration: 0.15)) { clamp(frame) } },
                            DragGesture()
                                .onChanged { offset = CGSize(width: lastOffset.width + $0.translation.width,
                                                             height: lastOffset.height + $0.translation.height) }
                                .onEnded { _ in withAnimation(.easeOut(duration: 0.15)) { clamp(frame) }; lastOffset = offset }
                        )
                    )
            }
            .overlay(alignment: .top) { topBar }
            .overlay(alignment: .bottom) { bottomBar(frame) }
        }
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
    }

    private func cropFrame(in size: CGSize) -> CGSize {
        let w = size.width - 36
        let h = w / aspect
        let maxH = size.height - 220
        if h > maxH { return CGSize(width: maxH * aspect, height: maxH) }
        return CGSize(width: w, height: h)
    }

    private func cropShape(_ frame: CGSize) -> some InsettableShape {
        RoundedRectangle(cornerRadius: aspect == 1 ? frame.width / 2 : 6, style: .continuous)
    }

    private func framed(_ frame: CGSize) -> some View {
        Image(uiImage: image).resizable().scaledToFill()
            .frame(width: frame.width, height: frame.height)
            .scaleEffect(scale)
            .offset(offset)
            .frame(width: frame.width, height: frame.height)
    }

    /// Keep the image covering the crop frame (no empty edges).
    private func clamp(_ frame: CGSize) {
        let base = max(frame.width / image.size.width, frame.height / image.size.height)
        let dispW = image.size.width * base * scale
        let dispH = image.size.height * base * scale
        let maxX = max(0, (dispW - frame.width) / 2)
        let maxY = max(0, (dispH - frame.height) / 2)
        offset = CGSize(width: min(maxX, max(-maxX, offset.width)),
                        height: min(maxY, max(-maxY, offset.height)))
        lastOffset = offset
    }

    @MainActor private func renderCrop(_ frame: CGSize) -> UIImage? {
        let content = framed(frame).frame(width: frame.width, height: frame.height).clipped()
        let renderer = ImageRenderer(content: content)
        renderer.scale = max(1, targetWidth / frame.width)
        renderer.isOpaque = true
        return renderer.uiImage
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 38, height: 38)
            }
            Spacer()
        }
        .padding(.horizontal, OnvoSpacing.sm)
    }

    private func bottomBar(_ frame: CGSize) -> some View {
        HStack {
            Spacer()
            Button {
                if let cropped = renderCrop(frame) { onComplete(cropped) }
                dismiss()
            } label: {
                Text(tr("crop.use"))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(OnvoColor.brand, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, OnvoSpacing.lg).padding(.bottom, OnvoSpacing.lg)
    }
}

/// Identifiable box so a picked image can drive a crop `fullScreenCover(item:)`.
struct CropCandidate: Identifiable {
    let id = UUID()
    let image: UIImage
}
