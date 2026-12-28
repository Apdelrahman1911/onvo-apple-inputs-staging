import SwiftUI

/// Every color of a conversation, and what is drawn behind it.
struct ChatLook: Equatable {
    /// Own bubbles: one color, or several from the top of the screen to its end.
    var mine: [Color]
    var onMine: Color
    var onMineSecondary: Color
    /// The bubbles of the others.
    var theirs: Color
    /// Links, and the frame around what is about the viewer.
    var accent: Color
    /// Words that stand on the ground itself, such as the day and the time.
    var quiet: Color
    var ground: Color
    var ink: [Color] = []
    var pattern: ChatPattern?

    /// The app as it is, without a theme.
    static let standard = ChatLook(mine: [OnvoColor.action], onMine: OnvoColor.onAction, onMineSecondary: OnvoColor.onActionSecondary,
                                   theirs: OnvoColor.bubble, accent: OnvoColor.accent, quiet: OnvoColor.textTertiary, ground: OnvoColor.canvas)

    var isStandard: Bool { self == .standard }

    private init(mine: [Color], onMine: Color, onMineSecondary: Color, theirs: Color, accent: Color, quiet: Color, ground: Color) {
        self.mine = mine
        self.onMine = onMine
        self.onMineSecondary = onMineSecondary
        self.theirs = theirs
        self.accent = accent
        self.quiet = quiet
        self.ground = ground
    }

    init(_ theme: ChatSkin?) {
        guard let theme else {
            self = .standard
            return
        }
        let tones = theme.tones
        self.init(mine: tones.mine, onMine: tones.onMine, onMineSecondary: tones.onMine.opacity(0.76), theirs: tones.theirs,
                  accent: tones.accent, quiet: OnvoColor.textSecondary, ground: tones.ground)
        ink = tones.ink
        pattern = tones.pattern
    }
}

private struct ChatTones {
    var ground: Color
    var ink: [Color] = []
    var pattern: ChatPattern?
    var mine: [Color]
    var onMine: Color = .white
    var theirs: Color
    var accent: Color
}

private extension ChatSkin {
    var tones: ChatTones {
        switch self {
        case .mono:
            ChatTones(ground: Color(light: 0xFFFFFF, dark: 0x000000), mine: [Color(light: 0x161616, dark: 0xFFFFFF)],
                      onMine: Color(light: 0xFFFFFF, dark: 0x111111), theirs: Color(light: 0xEFEFEF, dark: 0x1E1E1E),
                      accent: Color(light: 0x161616, dark: 0xFFFFFF))
        case .lemon:
            ChatTones(ground: Color(light: 0xF4FAE1, dark: 0x0A0A0A), ink: [Color(light: Tone(0x7D9A2E, 0.34), dark: Tone(0xFFFFFF, 0.11))], pattern: .signs,
                      mine: [OnvoColor.lemon], onMine: OnvoColor.onAction, theirs: Color(light: 0xFFFFFF, dark: 0x1E1E1E),
                      accent: OnvoColor.accent)
        case .tide:
            ChatTones(ground: Color(light: 0xE3EEF7, dark: 0x0A131D), ink: [Color(light: Tone(0x2F77B5, 0.22), dark: Tone(0x8CC4FF, 0.12))], pattern: .waves,
                      mine: [Color(hex: 0x2374CC), Color(hex: 0x0F5AAB)], theirs: Color(light: 0xFFFFFF, dark: 0x17273A),
                      accent: Color(light: 0x0F5AAB, dark: 0x8CC4FF))
        case .ember:
            ChatTones(ground: Color(light: 0xFBEBE1, dark: 0x160C08), ink: [Color(light: Tone(0xC8481F, 0.42), dark: Tone(0xFF9A6B, 0.34))], pattern: .sparks,
                      mine: [Color(hex: 0xCF4519), Color(hex: 0xAB2B0E)], theirs: Color(light: 0xFFFFFF, dark: 0x2B1A13),
                      accent: Color(light: 0xAB2B0E, dark: 0xFF9A6B))
        case .orchid:
            ChatTones(ground: Color(light: 0xF5EAF8, dark: 0x140B18), ink: [Color(light: Tone(0x8B3DB0, 0.18), dark: Tone(0xD9A1F2, 0.12))], pattern: .petals,
                      mine: [Color(hex: 0x9A44C0), Color(hex: 0x7429A0)], theirs: Color(light: 0xFFFFFF, dark: 0x281A2E),
                      accent: Color(light: 0x7429A0, dark: 0xD9A1F2))
        case .moss:
            ChatTones(ground: Color(light: 0xEDF0E2, dark: 0x10110C), ink: [Color(light: Tone(0x5B7430, 0.28), dark: Tone(0xD5DDBB, 0.12))], pattern: .leaves,
                      mine: [Color(hex: 0x5B7532), Color(hex: 0x435C1F)], theirs: Color(light: 0xFFFFFF, dark: 0x23251C),
                      accent: Color(light: 0x435C1F, dark: 0xCDD9A6))
        case .dune:
            ChatTones(ground: Color(light: 0xF7ECD9, dark: 0x15100A), ink: [Color(light: Tone(0xA5722F, 0.32), dark: Tone(0xE9C48C, 0.16))], pattern: .ridges,
                      mine: [Color(hex: 0x946021), Color(hex: 0x754612)], theirs: Color(light: 0xFFFDF9, dark: 0x2A2115),
                      accent: Color(light: 0x754612, dark: 0xE9C48C))
        case .midnight:
            ChatTones(ground: Color(light: 0xE5E7F6, dark: 0x080A18), ink: [Color(light: Tone(0x3E45B5, 0.42), dark: Tone(0xC5CAFF, 0.42))], pattern: .stars,
                      mine: [Color(hex: 0x555CDC), Color(hex: 0x353BB0)], theirs: Color(light: 0xFFFFFF, dark: 0x1A1D38),
                      accent: Color(light: 0x353BB0, dark: 0xAEB5FF))
        case .frost:
            ChatTones(ground: Color(light: 0xE8F1F3, dark: 0x0A1113), ink: [Color(light: Tone(0x2F7F8F, 0.20), dark: Tone(0xA5E3EE, 0.11))], pattern: .facets,
                      mine: [Color(hex: 0x24788A), Color(hex: 0x155A69)], theirs: Color(light: 0xFFFFFF, dark: 0x18272B),
                      accent: Color(light: 0x155A69, dark: 0xA5E3EE))
        case .cherry:
            ChatTones(ground: Color(light: 0xFCE8EC, dark: 0x17090D), ink: [Color(light: Tone(0xC7284C, 0.26), dark: Tone(0xFF9DB0, 0.16))], pattern: .cherries,
                      mine: [Color(hex: 0xD62E57), Color(hex: 0xAE1540)], theirs: Color(light: 0xFFFFFF, dark: 0x2D181E),
                      accent: Color(light: 0xAE1540, dark: 0xFF9DB0))
        case .arcade:
            ChatTones(ground: Color(light: 0xFFF5D1, dark: 0x0D0C08), ink: [Color(light: Tone(0x8A6A00, 0.26), dark: Tone(0xFFD84A, 0.15))], pattern: .pixels,
                      mine: [Color(hex: 0xFFD429)], onMine: Color(hex: 0x1A1500), theirs: Color(light: 0xFFFFFF, dark: 0x25221A),
                      accent: Color(light: 0x6E5300, dark: 0xFFD84A))
        case .aurora:
            ChatTones(ground: Color(light: 0xEDF2F6, dark: 0x090C13),
                      ink: [Color(light: Tone(0x0C7C6E, 0.34), dark: Tone(0x5FE0CC, 0.26)), Color(light: Tone(0x2F5FD0, 0.30), dark: Tone(0x86A6FF, 0.24)),
                            Color(light: Tone(0x8436C4, 0.32), dark: Tone(0xD79BFF, 0.26))], pattern: .flow,
                      mine: [Color(hex: 0x0B7467), Color(hex: 0x2F5FD0), Color(hex: 0x8436C4)], theirs: Color(light: 0xFFFFFF, dark: 0x1A1F2C),
                      accent: Color(light: 0x2F5FD0, dark: 0x9DB8FF))
        }
    }
}

extension EnvironmentValues {
    @Entry var chatLook = ChatLook.standard
    /// An own picture lies behind the chat.
    @Entry var isOnChatPicture = false
}

extension View {
    /// Small words that stand on the ground of a chat. On a picture they get a plate, because nobody knows its colors.
    func onChatPicture() -> some View { modifier(ChatPlate()) }
}

private struct ChatPlate: ViewModifier {
    @Environment(\.isOnChatPicture) private var isOnPicture

    func body(content: Content) -> some View {
        if isOnPicture {
            content.padding(.horizontal, 8).padding(.vertical, 3).background(.regularMaterial, in: RoundedRectangle.onvo(OnvoRadius.md))
        } else {
            content
        }
    }
}

/// The color of an own bubble. With several, a bubble has the ones of its place on the screen, so they change while it moves.
struct OwnBubbleColor: View {
    let colors: [Color]

    var body: some View {
        if colors.count == 1 {
            colors[0]
        } else {
            GeometryReader { box in
                let frame = box.frame(in: .global), screen = UIScreen.main.bounds.height
                LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.5, y: -frame.minY / max(frame.height, 1)),
                               endPoint: UnitPoint(x: 0.5, y: (screen - frame.minY) / max(frame.height, 1)))
            }
        }
    }
}

/// What lies behind a conversation: the drawing of its theme, or an own picture.
struct ChatGround: View {
    let look: ChatLook
    var photo: UIImage?
    var zoom: CGFloat = 1

    var body: some View {
        if let photo {
            Color.clear
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .overlay(Color(light: Tone(0xFFFFFF, 0.14), dark: Tone(0x000000, 0.36)))
                .clipped()
                .accessibilityHidden(true)
        } else {
            look.ground.overlay {
                if let pattern = look.pattern { ChatPatternView(pattern: pattern, ink: look.ink, ground: look.ground, zoom: zoom) }
            }
        }
    }
}
