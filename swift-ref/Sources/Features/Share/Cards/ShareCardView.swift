import SwiftUI

/// One picture on its canvas, independent of the theme, language and text size of the phone.
struct ShareCardView: View {
    let design: ShareDesign
    let data: ShareCardData
    let canvas: ShareCanvas

    var body: some View {
        ZStack {
            CardBackdrop(design: design, data: data, canvas: canvas)
            card
        }
        .frame(width: canvas.size.width, height: canvas.size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.layoutDirection, data.direction)
    }

    @ViewBuilder
    private var card: some View {
        switch design {
        case .cinema: CinemaCard(data: data, canvas: canvas)
        case .glass: GlassCard(data: data, canvas: canvas)
        case .pass: PassCard(data: data, canvas: canvas)
        case .chat: ChatCard(data: data, canvas: canvas)
        case .sticker: StickerCard(data: data, canvas: canvas)
        case .album: AlbumCard(data: data, canvas: canvas)
        case .print: PrintCard(data: data, canvas: canvas)
        case .night: StatementCard(data: data, canvas: canvas, ink: .onDark)
        case .paper: StatementCard(data: data, canvas: canvas, ink: .onLight)
        case .lemon: StatementCard(data: data, canvas: canvas, ink: .onLemon)
        case .aura: AuraCard(data: data, canvas: canvas)
        case .receipt: ReceiptCard(data: data, canvas: canvas)
        case .lock: LockCard(data: data, canvas: canvas)
        case .holo: HoloCard(data: data, canvas: canvas)
        case .magazine: MagazineCard(data: data, canvas: canvas)
        case .arcade: ArcadeCard(data: data, canvas: canvas)
        case .cartridge: CartridgeCard(data: data, canvas: canvas)
        case .neon: NeonCard(data: data, canvas: canvas)
        case .comic: ComicCard(data: data, canvas: canvas)
        case .duotone: DuotoneCard(data: data, canvas: canvas)
        case .popup: PopupCard(data: data, canvas: canvas)
        case .board: BoardCard(data: data, canvas: canvas)
        }
    }
}

/// What stands behind the card, up to the edges of the picture.
private struct CardBackdrop: View {
    let design: ShareDesign
    let data: ShareCardData
    let canvas: ShareCanvas

    var body: some View {
        switch design {
        case .cinema: CinemaBackdrop(data: data, canvas: canvas)
        case .glass, .pass, .album, .print: MeltedBackdrop(data: data)
        case .chat, .night: NightBackdrop(data: data)
        case .paper: OnvoColor.CardTone.paper
        case .lemon: OnvoColor.lemon
        case .sticker: LemonBackdrop(canvas: canvas)
        case .aura: AuraBackdrop(canvas: canvas)
        case .receipt: ReceiptBackdrop()
        case .lock: LockBackdrop(data: data)
        case .holo: HoloBackdrop(data: data)
        case .magazine: MagazineBackdrop(data: data)
        case .arcade: ArcadeBackdrop()
        case .cartridge: CartridgeBackdrop()
        case .neon: NeonBackdrop(canvas: canvas)
        case .comic: ComicBackdrop()
        case .duotone: DuotoneBackdrop(data: data, canvas: canvas)
        case .popup: PopupBackdrop()
        case .board: BoardBackdrop()
        }
    }
}

/// The colors of the art, as in the player of a song.
struct MeltedBackdrop: View {
    let data: ShareCardData
    var shade = 0.26

    var body: some View {
        ZStack {
            OnvoColor.CardTone.night
            if let colors = data.melted { CardFill(picture: colors) } else { NightBackdrop(data: data) }
            Color.black.opacity(shade)
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.34)], startPoint: .center, endPoint: .bottom)
        }
    }
}

/// Black, with a breath of the art at the top.
private struct NightBackdrop: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            Color.black
            if let colors = data.melted {
                CardFill(picture: colors).opacity(0.42)
                    .mask(LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.62)))
            }
        }
    }
}

/// Lime with the name of ONVO running over its edges.
private struct LemonBackdrop: View {
    let canvas: ShareCanvas

    var body: some View {
        ZStack {
            OnvoColor.lemon
            VStack(spacing: 26) {
                ForEach(0..<8, id: \.self) { row in
                    Image("OnvoWordmark").renderingMode(.template).resizable().scaledToFit()
                        .frame(width: 470)
                        .offset(x: row.isMultiple(of: 2) ? -46 : 46)
                }
            }
            .foregroundStyle(OnvoColor.CardTone.lemonShade)
            .rotationEffect(.degrees(-12))
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(width: canvas.size.width, height: canvas.size.height)
    }
}
