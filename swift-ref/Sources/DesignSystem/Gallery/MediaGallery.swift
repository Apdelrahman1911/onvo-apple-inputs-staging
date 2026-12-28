#if DEBUG
import SwiftUI

/// Pictures, people and media in every state, one page per component.
struct MediaGallery: View {
    enum Page: String, CaseIterable, Identifiable {
        case covers = "CoverImage", avatars = "Avatar", stacks = "AvatarStack", badges = "BadgeSeal", names = "MemberName"
        case grid = "MediaGrid", embeds = "MediaEmbed", picking = "MediaPicker", social = "SocialMark"

        var id: Self { self }
    }

    @State private var page: Page

    init(page: Page = .covers) { _page = State(initialValue: page) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    Section {
                        content
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, OnvoSpacing.lg)
                    } header: {
                        ChipBar(selection: $page, choices: Page.allCases.map { Choice($0, $0.rawValue) }).pinnedHeader()
                    }
                }
            }
            .background(OnvoColor.canvas)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .covers: CoversPage()
        case .avatars: AvatarsPage()
        case .stacks: StacksPage()
        case .badges: BadgesPage()
        case .names: NamesPage()
        case .grid: GridPage()
        case .embeds: EmbedsPage()
        case .picking: PickingPage()
        case .social: SocialPage()
        }
    }
}

/// Pictures that need no network.
@MainActor
private enum SamplePicture {
    static let wide = (0..<5).map { draw($0, size: CGSize(width: 1280, height: 720)) }
    static let faces = (0..<5).map { draw($0 + 5, size: CGSize(width: 400, height: 400)) }
    static let tall = draw(3, size: CGSize(width: 720, height: 1280))
    /// Has the form of an address and no picture behind it.
    static let broken = "data:image/png;base64,AAAA"

    private static func draw(_ seed: Int, size: CGSize) -> String {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(size: size, format: format).pngData { renderer in
            let hue = CGFloat(seed) * 0.13
            UIColor(hue: (hue + 0.05).truncatingRemainder(dividingBy: 1), saturation: 0.6, brightness: 0.45, alpha: 1).setFill()
            renderer.fill(CGRect(origin: .zero, size: size))
            for ring in 0..<6 {
                UIColor(hue: (hue + CGFloat(ring) * 0.03).truncatingRemainder(dividingBy: 1), saturation: 0.7, brightness: 0.95, alpha: 0.28).setFill()
                let side = size.height * (1.2 - CGFloat(ring) * 0.18)
                renderer.cgContext.fillEllipse(in: CGRect(x: size.width * 0.62 - side / 2, y: size.height * 0.58 - side / 2, width: side, height: side))
            }
        }
        return "data:image/png;base64," + data.base64EncodedString()
    }
}

@MainActor
private enum SamplePeople {
    static var all: [Author] {
        let names = [sample("Sana Rahimi", "سناء رحيمي"), sample("Kenji Mori", "كنجي موري"), sample("Ava Stone", "آفا ستون"),
                     sample("Diego Alvarez", "دييغو ألفاريز"), sample("Maya Lin", "مايا لين")]
        return names.enumerated().map { index, name in
            Author(id: "\(index)", username: "player_\(index)", displayName: name, avatarUrl: SamplePicture.faces[index],
                   isVerified: index % 2 == 0, bio: index == 1 ? sample("Makes small games about trains.", "أصنع ألعابًا صغيرة عن القطارات.") : nil)
        }
    }
}

private struct CoversPage: View {
    var body: some View {
        GalleryGroup("wide, with an overlay") {
            CoverImage(SamplePicture.wide[0], title: "Mosslight", radius: OnvoRadius.xxl) {
                HStack(spacing: 6) {
                    LiveDot()
                    Text(verbatim: "5/8").onvoLabelFont(.caption, weight: .semibold)
                }
                .foregroundStyle(.white)
                .padding(10)
                .background(.black.opacity(0.6), in: Capsule())
                .padding(12)
            }
        }
        GalleryGroup("hero, art of another shape") {
            HStack(spacing: OnvoSpacing.md) {
                CoverImage(SamplePicture.wide[1], title: "Afterglow", ratio: .hero)
                CoverImage(SamplePicture.wide[1], title: "Afterglow", ratio: .hero, fit: .blurredEdges)
            }
        }
        GalleryGroup("square, missing and broken") {
            HStack(spacing: OnvoSpacing.md) {
                CoverImage(SamplePicture.wide[2], title: "Timberline", ratio: .square, radius: OnvoRadius.lg)
                CoverImage(nil, title: "Switchback", ratio: .square, radius: OnvoRadius.lg)
                CoverImage(SamplePicture.broken, title: "واحة", ratio: .square, radius: OnvoRadius.lg)
            }
        }
    }
}

private struct AvatarsPage: View {
    var body: some View {
        GalleryGroup("photo, initial, unknown, guest") {
            HStack(spacing: OnvoSpacing.lg) {
                Avatar(url: SamplePicture.faces[0], name: "Sana", size: 56)
                Avatar(url: nil, name: sample("Kenji", "كنجي"), size: 56)
                Avatar(url: nil, name: "", size: 56)
                GuestAvatar(size: 56)
            }
        }
        GalleryGroup("own story, unseen, seen, live") {
            HStack(spacing: OnvoSpacing.lg) {
                Avatar(url: SamplePicture.faces[1], name: "Kenji", size: 68, ring: .own)
                Avatar(url: SamplePicture.faces[2], name: "Ava", size: 68, ring: .unseen)
                Avatar(url: SamplePicture.faces[3], name: "Diego", size: 68, ring: .seen)
                Avatar(url: SamplePicture.faces[4], name: "Maya", size: 68, isLive: true)
            }
        }
        GalleryGroup("20 to 96 points") {
            HStack(spacing: OnvoSpacing.md) {
                ForEach([20, 28, 40, 64, 96] as [CGFloat], id: \.self) { Avatar(url: SamplePicture.faces[0], name: "Sana", size: $0, ring: $0 > 60 ? .unseen : nil) }
            }
        }
    }
}

private struct StacksPage: View {
    var body: some View {
        GalleryGroup("three, more, many") {
            AvatarStack(Array(SamplePeople.all.prefix(3)))
            AvatarStack(SamplePeople.all, max: 3)
            AvatarStack(SamplePeople.all, max: 4, total: 240, size: 40)
        }
    }
}

private struct BadgesPage: View {
    var body: some View {
        GalleryGroup("18 and 56 points") {
            ForEach(BadgeArtwork.allCases, id: \.self) { artwork in
                HStack(spacing: OnvoSpacing.lg) {
                    BadgeSeal(artwork, size: 56)
                    BadgeSeal(artwork)
                    Text(BadgeMark(artwork).title).onvoFont(.callout)
                }
            }
        }
    }
}

private struct NamesPage: View {
    private let long = "Alexandria Montgomery-Fitzgerald of the North"

    var body: some View {
        GalleryGroup("rows") {
            MemberName("Sana Rahimi", badges: [BadgeMark(.creator)])
            MemberName("سناء رحيمي", badges: [BadgeMark(.crown), BadgeMark(.plus)])
            MemberName(long, badges: [BadgeMark(.arcade)], style: .meta).frame(width: 180, alignment: .leading)
        }
        GalleryGroup("headings that wrap") {
            MemberName(long, badges: [BadgeMark(.crown), BadgeMark(.plus)], style: .largeTitle, wraps: true)
            MemberName("سناء رحيمي", badges: [.verified], style: .title, wraps: true)
        }
    }
}

private struct GridPage: View {
    var body: some View {
        GalleryGroup("one, two, three and more") {
            ForEach([1, 2, 3, 5], id: \.self) { MediaGrid(MediaItem.list(Array(SamplePicture.wide.prefix($0))), maxHeight: 220) }
        }
        GalleryGroup("upright and broken") {
            MediaGrid(MediaItem.list([SamplePicture.tall, SamplePicture.broken]))
        }
    }
}

private struct EmbedsPage: View {
    private var film: AnyCodable {
        AnyCodable(.object([
            "title": .string("Night Train"), "backdrop": .string(SamplePicture.wide[4]), "image": .string(SamplePicture.tall),
            "meta": .object(["rate": .double(7.8), "runtime": .int(118), "year": .int(2024),
                             "overview": .string("A conductor finds a passenger who boarded forty years ago.")]),
        ]))
    }
    private var song: AnyCodable {
        AnyCodable(.object([
            "title": .string("Slow Orbit"), "subtitle": .string("Lantern Club"), "image": .string(SamplePicture.faces[2]),
            "meta": .object(["url": .string("https://open.spotify.com/track/0")]),
        ]))
    }

    var body: some View {
        GalleryGroup("photo") { MediaEmbed(url: SamplePicture.wide[3], type: "image/png", maxHeight: 200) }
        GalleryGroup("film") { MediaEmbed(url: "", type: "movie", media: film) }
        GalleryGroup("song, with and without a link") {
            MediaEmbed(url: "", type: "song", media: song)
            CatalogLabel(title: "Slow Orbit", subtitle: nil, artwork: nil)
        }
        GalleryGroup("link, video link, gone") {
            MediaEmbed(url: "https://www.example.com/devlog/12", type: "link")
            MediaEmbed(url: "https://youtu.be/aqz-KE-bpKQ", type: "link")
            MediaEmbed(url: "", type: "movie")
        }
    }
}

private struct PickingPage: View {
    @State private var image: UIImage?
    @State private var candidate: CropCandidate?

    var body: some View {
        GalleryGroup("ImageCropper") {
            OnvoButton("4:5", kind: .secondary) { candidate = sampleCandidate }
        }
        .fullScreenCover(item: $candidate) { candidate in
            ImageCropper(image: candidate.image, aspect: 4 / 5) { image = $0 }
        }
    }

    private var sampleCandidate: CropCandidate? {
        guard let comma = SamplePicture.tall.firstIndex(of: ","),
              let data = Data(base64Encoded: String(SamplePicture.tall[comma...].dropFirst())) else { return nil }
        return PickedPhoto.decode(data).map(CropCandidate.init)
    }
}

private struct SocialPage: View {
    var body: some View {
        GalleryGroup("on the page, on a disc") {
            FlowLayout(spacing: OnvoSpacing.lg) {
                ForEach(LinkType.allCases, id: \.self) { SocialMark($0, size: 26).foregroundStyle(SocialBrand.glyphColor($0)) }
            }
            FlowLayout(spacing: OnvoSpacing.lg) {
                ForEach(LinkType.allCases, id: \.self) { SocialMark($0, size: 44, onDisc: true) }
            }
        }
    }
}

#Preview { MediaGallery() }
#endif
