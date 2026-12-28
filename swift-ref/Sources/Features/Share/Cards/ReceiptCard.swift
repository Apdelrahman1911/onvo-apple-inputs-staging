import SwiftUI

/// The bill for a good time: on thermal paper, with nothing to pay.
struct ReceiptBackdrop: View {
    var body: some View {
        ZStack {
            OnvoColor.lemon
            CardDots(color: .card(0x9EDB2E), step: 15) { place in 0.18 + 0.62 * abs(place.x - 0.5) * abs(place.y - 0.5) * 2.6 }
        }
    }
}

struct ReceiptCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = Color.card(0x15170F)

    var body: some View {
        CardFit { room in
            VStack(spacing: room == .ample ? 15 : 9) {
                CardLogo(color: ink, height: room == .ample ? 36 : 26)
                line(OnvoFormat.leftToRight(data.address), 13).foregroundStyle(ink.opacity(0.66))
                rule
                row(Date.now.formatted(.dateTime.day().month(.abbreviated).locale(AppLocale.current.format())), Date.now.formatted(.dateTime.hour().minute().locale(AppLocale.current.format())))
                row(data.label.uppercased(), "× 1")
                rule
                if let asked = data.asked { mono(asked, 14, .regular).opacity(0.7).lineLimit(room == .ample ? 3 : 1).frame(maxWidth: .infinity, alignment: .leading) }
                mono(data.headline, CardWords.size(of: data.headline, room == .ample ? (34, 17) : (24, 14)), .bold)
                    .lineLimit(room == .ample ? 9 : 4).frame(maxWidth: .infinity, alignment: .leading)
                if let details = data.details { mono(details, 14, .regular).lineLimit(room == .ample ? 3 : 1).frame(maxWidth: .infinity, alignment: .leading) }
                rule
                row(data.speakerName, "0.00")
                if room != .tight {
                    CardBarcode(text: data.address + data.headline, color: ink).frame(height: room == .ample ? 54 : 30).padding(.top, 4)
                    if let call = data.call { mono(call.uppercased(), 13, .semibold) } else if let handle = data.handle { mono(handle, 13, .semibold) }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, room == .ample ? 34 : 22)
            .frame(width: 292)
            .background(ReceiptPaper().fill(Color.card(0xFDFDF8)))
            .overlay(LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0), .black.opacity(0.03)], startPoint: .leading, endPoint: .trailing).clipShape(ReceiptPaper()))
            .shadow(color: .card(0x2A4400, 0.34), radius: 24, y: 16)
            .rotationEffect(.degrees(-2.4))
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 22 : 10)
    }

    private var rule: some View {
        Rectangle().fill(.clear).frame(height: 1).overlay { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 244, y: 0)) }.stroke(ink.opacity(0.5), style: StrokeStyle(lineWidth: 1.4, dash: [5, 4])) }
    }

    private func row(_ left: String, _ right: String) -> some View {
        HStack(spacing: 10) {
            line(left, 14).lineLimit(1)
            Spacer(minLength: 0)
            line(right, 14).fixedSize()
        }
        .foregroundStyle(ink)
    }

    private func line(_ text: String, _ size: CGFloat) -> Text { Text(verbatim: text).font(.system(size: size, weight: .medium, design: .monospaced)) }
    private func mono(_ text: String, _ size: CGFloat, _ weight: Font.Weight) -> some View {
        Text(verbatim: text).font(.system(size: size, weight: weight, design: .monospaced)).foregroundStyle(ink).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
    }
}

/// Paper that was torn off at both ends.
private struct ReceiptPaper: Shape {
    func path(in rect: CGRect) -> Path {
        let teeth = 24, step = rect.width / CGFloat(teeth), depth: CGFloat = 7
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + depth))
            for tooth in 0..<teeth {
                path.addLine(to: CGPoint(x: rect.minX + (CGFloat(tooth) + 0.5) * step, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX + CGFloat(tooth + 1) * step, y: rect.minY + depth))
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - depth))
            for tooth in (0..<teeth).reversed() {
                path.addLine(to: CGPoint(x: rect.minX + (CGFloat(tooth) + 0.5) * step, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX + CGFloat(tooth) * step, y: rect.maxY - depth))
            }
            path.closeSubpath()
        }
    }
}
