import SwiftUI

/// The available share-card looks, in picker order. The `free` set below is
/// available to everyone; the rest are an onvo Plus perk (the "customize your
/// share card" premium feature). Free cards are grouped at the front (Noir,
/// Mono, Container) and the tail (Midnight, Spotlight, Ocean); the premium looks
/// sit in between, so the picker opens on a usable free style.
///
/// To ship a new template: add a `case` here and a matching branch in
/// `ShareCardView.body`, then drop a `<Name>Card.swift` in this folder.
enum ShareCardTemplate: String, CaseIterable, Identifiable {
    case noir, mono, container, aurora, sunset, minimal, frost, retro, bubble, midnight, spotlight, ocean

    var id: String { rawValue }
    @MainActor var title: String { tr("share.template.\(rawValue)") }

    /// Templates anyone can share without onvo Plus.
    static let free: Set<ShareCardTemplate> = [.noir, .mono, .container, .midnight, .spotlight, .ocean]

    /// The default look the share sheet opens on — the first free template.
    static let initial: ShareCardTemplate = .noir

    /// Everything outside `free` requires onvo Plus.
    var isPremium: Bool { !Self.free.contains(self) }
}

/// Renders the chosen template at the fixed 9:16 card canvas. `Group { switch }`
/// keeps a single opaque return type across the template branches (no `AnyView`).
struct ShareCardView: View {
    let template: ShareCardTemplate
    let data: ShareCardData

    /// Logical canvas — rendered at 3× for a crisp 1080×1920 export.
    static let size = CGSize(width: 360, height: 640)

    var body: some View {
        Group {
            switch template {
            case .noir:      NoirCard(data: data)
            case .mono:      MonoCard(data: data)
            case .container: ContainerCard(data: data)
            case .aurora:    AuroraCard(data: data)
            case .sunset:    SunsetCard(data: data)
            case .minimal:   MinimalCard(data: data)
            case .frost:     FrostCard(data: data)
            case .retro:     RetroCard(data: data)
            case .bubble:    BubbleCard(data: data)
            case .midnight:  MidnightCard(data: data)
            case .spotlight: SpotlightCard(data: data)
            case .ocean:     OceanCard(data: data)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }
}
