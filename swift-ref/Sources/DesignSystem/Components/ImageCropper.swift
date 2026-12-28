import SwiftUI
import UIKit

/// Fits a photo into a fixed shape: square for avatars, 9:16 for stories, 4:5 for posts.
/// What is inside the frame is what the caller gets.
struct ImageCropper: View {
    private let aspect: CGFloat
    private let targetWidth: CGFloat
    private let onComplete: (UIImage) -> Void
    @State private var image: UIImage
    @State private var controller = CropController()
    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - aspect: width divided by height. A square is shown as a circle, like an avatar.
    ///   - targetWidth: width of the result in pixels.
    init(image: UIImage, aspect: CGFloat = 1, targetWidth: CGFloat = 1080, onComplete: @escaping (UIImage) -> Void) {
        self.aspect = aspect
        self.targetWidth = targetWidth
        self.onComplete = onComplete
        _image = State(initialValue: image)
    }

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let insets = proxy.safeAreaInsets
                let screen = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                                    height: proxy.size.height + insets.top + insets.bottom)
                let geometry = CropGeometry(screen: screen, aspect: aspect, top: insets.top + 68, bottom: insets.bottom + 100)
                ZStack {
                    CropCanvas(image: image, geometry: geometry, controller: controller)
                        .accessibilityElement()
                        .accessibilityLabel(tr("settings.profileForm.crop"))
                        .accessibilityAddTraits(.isImage)
                        .accessibilityAdjustableAction { controller.zoom(by: $0 == .increment ? 1.25 : 0.8) }
                    CropFrame(frame: geometry.frame, isRound: aspect == 1, showsGrid: controller.isMoving)
                }
                // Inside the reader: outside, it would not report the insets any more.
                .ignoresSafeArea()
            }
            VStack {
                topBar
                Spacer()
                OnvoButton(tr("settings.profileForm.usePhoto"), size: .large, fullWidth: true, action: finish)
                    .frame(maxWidth: 420)
                    .padding(.bottom, OnvoSpacing.lg)
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
    }

    private var topBar: some View {
        HStack {
            IconButton(.close, label: tr("common.close"), surface: .glass) { dismiss() }
            Spacer(minLength: OnvoSpacing.sm)
            Text(tr("settings.profileForm.crop"))
                .onvoFont(.headline)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityHidden(true)
            Spacer(minLength: OnvoSpacing.sm)
            IconButton(.rotate, label: tr("media.rotate"), surface: .glass) {
                image = image.turned()
                Haptics.play(.select)
            }
        }
        .padding(.top, OnvoSpacing.sm)
    }

    private func finish() {
        guard let result = controller.crop(width: targetWidth) else { return }
        onComplete(result)
        dismiss()
    }
}

/// Darkens what will be cut off. The thirds help to place a face while the picture moves.
private struct CropFrame: View {
    let frame: CGRect
    let isRound: Bool
    let showsGrid: Bool

    private var shape: RoundedRectangle {
        isRound ? RoundedRectangle(cornerRadius: frame.width / 2) : .onvo(OnvoRadius.lg)
    }

    var body: some View {
        ZStack {
            Path { path in
                path.addRect(CGRect(x: -2000, y: -2000, width: 6000, height: 6000))
                path.addPath(shape.path(in: frame))
            }
            .fill(.black.opacity(showsGrid ? 0.45 : 0.68), style: FillStyle(eoFill: true))
            ZStack {
                Thirds()
                    .stroke(.white.opacity(0.35), lineWidth: 0.5)
                    .opacity(showsGrid ? 1 : 0)
                shape.strokeBorder(.white.opacity(0.9), lineWidth: 1.5)
            }
            .clipShape(shape)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
        }
        .onvoAnimation(OnvoMotion.fade, value: showsGrid)
        .allowsHitTesting(false)
    }
}

private struct Thirds: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for part in [1.0 / 3, 2.0 / 3] {
                path.move(to: CGPoint(x: rect.width * part, y: 0))
                path.addLine(to: CGPoint(x: rect.width * part, y: rect.height))
                path.move(to: CGPoint(x: 0, y: rect.height * part))
                path.addLine(to: CGPoint(x: rect.width, y: rect.height * part))
            }
        }
    }
}

private extension UIImage {
    /// The picture turned a quarter to the left.
    func turned() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: size.height, height: size.width), format: format).image { renderer in
            renderer.cgContext.translateBy(x: 0, y: size.width)
            renderer.cgContext.rotate(by: -.pi / 2)
            draw(at: .zero)
        }
    }
}

/// A picked photo that waits to be cropped, for `fullScreenCover(item:)`.
struct CropCandidate: Identifiable {
    let id = UUID()
    let image: UIImage
}
