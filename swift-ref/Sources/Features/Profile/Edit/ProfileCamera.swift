import AVFoundation
import SwiftUI
import UIKit

/// The system's camera for one photo.
struct ProfileCamera: UIViewControllerRepresentable {
    let onPhoto: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    /// The camera shows a black picture after a refusal, so it is not offered then.
    static var isAvailable: Bool {
        let access = AVCaptureDevice.authorizationStatus(for: .video)
        return UIImagePickerController.isSourceTypeAvailable(.camera) && access != .denied && access != .restricted
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = UIImagePickerController.isCameraDeviceAvailable(.front) ? .front : .rear
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator { photo in
            dismiss()
            guard let photo else { return }
            Task {
                // Too many megapixels to crop smoothly.
                let small = await Task.detached { photo.jpegData(compressionQuality: 0.96).flatMap(PickedPhoto.decode) }.value
                // The next cover can only open once the camera is gone.
                try? await Task.sleep(for: .milliseconds(450))
                onPhoto(small ?? photo)
            }
        }
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let finish: (UIImage?) -> Void

        init(finish: @escaping (UIImage?) -> Void) { self.finish = finish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
    }
}
