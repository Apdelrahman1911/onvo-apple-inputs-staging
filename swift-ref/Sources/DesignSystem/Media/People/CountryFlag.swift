import SwiftUI

/// The flag of a country as a circle. The drawings are ONVO's own and come from the website, so a new one
/// needs no new version of the app. There is no emoji in its place.
struct CountryFlag: View {
    let country: OnvoCountry
    var size: CGFloat = 18

    init(_ country: OnvoCountry, size: CGFloat = 18) {
        self.country = country
        self.size = size
    }

    init?(code: String?, size: CGFloat = 18) {
        guard let country = code.flatMap({ OnvoCountry.byCode[$0.uppercased()] }) else { return nil }
        self.init(country, size: size)
    }

    var body: some View {
        RemoteImage("/flags/\(country.id.lowercased()).png", targetSize: CGSize(width: size, height: size)) { _ in
            Circle().fill(OnvoColor.fillPressed)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(OnvoColor.artEdge, lineWidth: 0.5))
        .accessibilityElement()
        .accessibilityLabel(country.name())
    }
}

/// The countries a room is open to, in one line: three flags and how many more.
struct CountryFlags: View {
    let codes: [String]
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 3) {
            ForEach(codes.prefix(3), id: \.self) { CountryFlag(code: $0, size: size) }
            if codes.count > 3 {
                Text(verbatim: OnvoFormat.leftToRight("+\(codes.count - 3)")).onvoFont(.caption)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}
