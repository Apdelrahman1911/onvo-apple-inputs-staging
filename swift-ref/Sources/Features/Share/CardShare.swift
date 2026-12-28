import CoreImage
import CoreImage.CIFilterBuiltins
import Photos
import SwiftUI
import UIKit

/// Draws the pictures and hands them to other apps.
@MainActor
enum CardShare {
    /// 1080 pixels wide at the usual scale.
    static func image(_ design: ShareDesign, _ data: ShareCardData, on canvas: ShareCanvas, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(design: design, data: data, canvas: canvas))
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// The colors of a picture, small and without detail. A blur of the full size would not survive the export.
    nonisolated static func melt(_ picture: UIImage) -> UIImage? {
        guard let source = picture.cgImage.map({ CIImage(cgImage: $0) }), source.extent.width > 0 else { return nil }
        let small = source.transformed(by: CGAffineTransform(scaleX: 180 / source.extent.width, y: 180 / source.extent.width))
        let vivid = CIFilter.colorControls()
        vivid.inputImage = small.clampedToExtent()
        vivid.saturation = 1.35
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = vivid.outputImage
        blur.radius = 24
        guard let output = blur.outputImage, let result = CIContext().createCGImage(output, from: small.extent) else { return nil }
        return UIImage(cgImage: result)
    }

    /// The picture in two colors: ink in its shadows and lime in its light.
    nonisolated static func duotone(_ picture: UIImage) -> UIImage? {
        guard let source = picture.cgImage.map({ CIImage(cgImage: $0) }), source.extent.width > 0 else { return nil }
        let strong = CIFilter.colorControls()
        strong.inputImage = source
        strong.saturation = 0
        strong.contrast = 1.42
        strong.brightness = 0.05
        let two = CIFilter.falseColor()
        two.inputImage = strong.outputImage
        two.color0 = CIColor(red: 0.055, green: 0.07, blue: 0.03)
        two.color1 = CIColor(red: 0.757, green: 0.984, blue: 0.333)
        guard let output = two.outputImage, let result = CIContext().createCGImage(output, from: source.extent) else { return nil }
        return UIImage(cgImage: result)
    }

    // MARK: Other apps

    enum Outcome { case opened, notInstalled, failed }

    /// Brings a picture to its place, by the way that works for this app.
    static func send(_ picture: UIImage, to spot: PictureSpot, way: PictureSpot.Way, link: URL?, text: String) async -> Outcome {
        switch (spot, way) {
        case (.instagramStory, .direct): return await openInstagram(picture, link: link)
        case (.snapchat, .direct): return await openSnapchat(picture, link: link)
        case (.x, _):
            guard let png = picture.pngData(), let page = SharePlatform.x.url(link: link ?? OnvoConfig.webBaseURL, text: text) else { return .failed }
            UIPasteboard.general.setData(png, forPasteboardType: "public.png")
            return await UIApplication.shared.open(page) ? .opened : .failed
        default:
            if let link { UIPasteboard.general.string = link.absoluteString }
            openSystemSheet([picture])
            return .opened
        }
    }

    /// The story editor of Instagram opens with the picture in it. It reads the pasteboard, where the link waits too: the sticker
    /// for links takes it from there. The picture lies there as an ordinary one as well, so it can also be pasted by hand.
    private static func openInstagram(_ picture: UIImage, link: URL?) async -> Outcome {
        guard let url = URL(string: "instagram-stories://share?source_application=\(OnvoConfig.instagramSource)") else { return .failed }
        guard UIApplication.shared.canOpenURL(url) else { return .notInstalled }
        guard let png = picture.pngData() else { return .failed }
        put(["com.instagram.sharedSticker.backgroundImage": png, "public.png": png], link: link)
        return await UIApplication.shared.open(url) ? .opened : .failed
    }

    /// The editor of Snapchat, by the address and the keys of its Creative Kit Lite.
    private static func openSnapchat(_ picture: UIImage, link: URL?) async -> Outcome {
        guard let id = OnvoConfig.snapClientID, var parts = URLComponents(string: "snapchat://creativekit/preview/1") else { return .failed }
        guard let page = parts.url, UIApplication.shared.canOpenURL(page) else { return .notInstalled }
        guard let png = picture.pngData() else { return .failed }
        put(["com.snapchat.creativekit.clientID": id, "com.snapchat.creativekit.backgroundImage": png], link: link)
        // Snapchat compares it, so nobody else can have changed the pasteboard in between.
        parts.queryItems = [URLQueryItem(name: "checkcount", value: String(UIPasteboard.general.changeCount)),
                            URLQueryItem(name: "clientId", value: id), URLQueryItem(name: "appDisplayName", value: OnvoConfig.Brand.appName)]
        guard let url = parts.url else { return .failed }
        return await UIApplication.shared.open(url) ? .opened : .failed
    }

    /// The pictures should not stay on the pasteboard for long.
    private static func put(_ item: [String: Any], link: URL?) {
        var item = item
        if let link { item["public.utf8-plain-text"] = link.absoluteString }
        UIPasteboard.general.setItems([item], options: [.expirationDate: Date(timeIntervalSinceNow: 300)])
    }

    static func openSystemSheet(_ items: [Any]) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first,
              var top = scene.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // An iPad shows a popover, and it needs a place to point at.
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 0, height: 0)
        sheet.popoverPresentationController?.permittedArrowDirections = []
        top.present(sheet, animated: true)
    }
}

extension PhotoLibrary {
    /// Adds a picture that the app drew itself.
    static func save(_ image: UIImage) async throws {
        guard let png = image.pngData() else { throw ImageError.unreadable }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw SaveError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png, options: nil)
        }
    }
}

extension ToastCenter {
    /// Saves a picture to Photos and says how it went.
    /// - Parameter denied: why the access is needed.
    func save(_ image: UIImage, denied: String) async {
        do {
            try await PhotoLibrary.save(image)
            Haptics.play(.success)
            success(tr("share.savedImage"))
        } catch PhotoLibrary.SaveError.denied {
            show(denied, style: .error, action: Toast.Action(title: tr("alerts.push.settings")) {
                if let settings = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(settings) }
            })
        } catch {
            self.error(tr("media.saveFailed"))
        }
    }
}
