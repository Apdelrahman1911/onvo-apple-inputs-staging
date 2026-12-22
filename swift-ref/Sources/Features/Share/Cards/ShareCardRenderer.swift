import SwiftUI
import UIKit
#if canImport(SCSDKCreativeKit)
import SCSDKCreativeKit
#endif

/// Rasterisation + cross-app delivery for a rendered share card.
@MainActor
enum CardShare {
    /// Render a card template to a high-resolution image (1080×1920 at 3×).
    static func render(_ view: ShareCardView, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    static var instagramAvailable: Bool {
        URL(string: "instagram-stories://share").map { UIApplication.shared.canOpenURL($0) } ?? false
    }

    /// Whether Snapchat is installed (requires `snapchat` in LSApplicationQueriesSchemes).
    /// When false there's no point showing a dedicated Snapchat action — it would
    /// just open the generic share sheet.
    static var snapchatInstalled: Bool {
        URL(string: "snapchat://").map { UIApplication.shared.canOpenURL($0) } ?? false
    }

    /// Push the card into the Instagram Stories composer as the story background
    /// (Instagram's documented pasteboard + URL-scheme handoff — no SDK needed).
    /// `source_application` is the Facebook App ID, used for attribution; falls
    /// back to the bundle id if none is configured.
    @discardableResult
    static func toInstagramStory(_ image: UIImage) -> Bool {
        let appID = OnvoConfig.facebookAppID ?? "me.onvo.app"
        guard let url = URL(string: "instagram-stories://share?source_application=\(appID)"),
              UIApplication.shared.canOpenURL(url),
              let png = image.pngData() else { return false }
        let items: [[String: Any]] = [["com.instagram.sharedSticker.backgroundImage": png]]
        UIPasteboard.general.setItems(items, options: [.expirationDate: Date(timeIntervalSinceNow: 60 * 5)])
        UIApplication.shared.open(url)
        return true
    }

    static func saveToPhotos(_ image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }

    /// True when the Creative Kit SDK is linked AND a Snap client id is configured —
    /// i.e. a direct "Share to Snapchat" is available (vs. the share-sheet fallback).
    static var snapchatDirectAvailable: Bool {
        #if canImport(SCSDKCreativeKit)
        return OnvoConfig.snapClientID != nil
        #else
        return false
        #endif
    }

    /// Push the card straight into Snapchat's editor via Creative Kit. Returns
    /// false (so callers fall back to the system share sheet) when the SDK isn't
    /// linked or no client id is set. The user must be logged into Snapchat.
    @discardableResult
    static func toSnapchat(_ image: UIImage) -> Bool {
        #if canImport(SCSDKCreativeKit)
        guard OnvoConfig.snapClientID != nil else { return false }
        let photo = SCSDKSnapPhoto(image: image)
        let content = SCSDKPhotoSnapContent(snapPhoto: photo)
        let api = SCSDKSnapAPI()
        api.startSending(content) { _ in }
        return true
        #else
        return false
        #endif
    }

    /// Present the system share sheet seeded with the card image — this is where
    /// X/Twitter, Snapchat, Messages, Mail, and every image-aware app appear.
    static func presentImageShare(_ image: UIImage) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first,
              let root = scene.keyWindow?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        let vc = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 0, height: 0)
            pop.permittedArrowDirections = []
        }
        top.present(vc, animated: true)
    }
}
