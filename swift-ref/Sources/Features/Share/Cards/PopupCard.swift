import SwiftUI

/// The desktop of another time, with one window too many.
struct PopupBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [.card(0xB7A6FF), .card(0xFFB3E6), .card(0xFFE3B3)], startPoint: .top, endPoint: .bottom)
            Canvas { canvas, area in
                var path = Path()
                for x in stride(from: 0, through: area.width, by: 24) { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: area.height)) }
                for y in stride(from: 0, through: area.height, by: 24) { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: area.width, y: y)) }
                canvas.stroke(path, with: .color(.white.opacity(0.42)), lineWidth: 1)
            }
        }
    }
}

struct PopupCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let line = Color.card(0x1B1430)

    var body: some View {
        CardFit { room in
            VStack(spacing: room == .ample ? -34 : -18) {
                if let scene = data.scene ?? data.speaker, room != .tight {
                    window(data.label, .card(0xFF8AD4)) {
                        CardFill(picture: scene).frame(height: room == .ample ? 214 : 112)
                    }
                    .frame(width: 262).frame(maxWidth: .infinity, alignment: .leading)
                }
                window(data.handle ?? "onvo.me", OnvoColor.lemon) {
                    VStack(alignment: .leading, spacing: room == .ample ? 12 : 7) {
                        if let asked = data.asked { Text(verbatim: asked).cardFont(.medium, 15).foregroundStyle(line.opacity(0.64)).lineLimit(room == .ample ? 3 : 1) }
                        CardWords(text: data.headline, color: line, sizes: room == .ample ? (34, 18) : (24, 14), lines: room == .ample ? 8 : 3)
                        if let details = data.details { Text(verbatim: details).cardFont(.regular, 16).foregroundStyle(line.opacity(0.7)).lineLimit(2) }
                        HStack(spacing: 10) {
                            Spacer(minLength: 0)
                            button("onvo.me", .white)
                            if let call = data.call, data.kind != .messageLink { button(call, OnvoColor.lemon) }
                        }
                        .padding(.top, 2)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white)
                }
                .frame(width: 292).frame(maxWidth: .infinity, alignment: .trailing)
                .overlay(alignment: .bottomTrailing) { Pointer().fill(.white).overlay { Pointer().stroke(line, style: StrokeStyle(lineWidth: 2.4, lineJoin: .round)) }.frame(width: 24, height: 34).offset(x: -26, y: 14) }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, canvas == .story ? canvas.margins.top - 14 : 14)
        .padding(.bottom, canvas == .story ? 34 : 0)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottom) { if canvas == .story { CardLogo(color: line, height: 30).padding(.bottom, 58) } }
    }

    private func button(_ text: String, _ color: Color) -> some View {
        Text(verbatim: text).cardFont(.semibold, 14).foregroundStyle(line).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 13).frame(height: 34)
            .background(color).overlay { Rectangle().strokeBorder(line, lineWidth: 2) }.background { Rectangle().fill(line).offset(x: 3, y: 3) }
    }

    private func window(_ title: String, _ color: Color, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(verbatim: title).cardFont(.semibold, 14).foregroundStyle(line).lineLimit(1)
                Spacer(minLength: 8)
                ForEach(0..<3, id: \.self) { index in
                    Canvas { canvas, area in
                        var path = Path()
                        let box = CGRect(origin: .zero, size: area).insetBy(dx: 4, dy: 4)
                        switch index {
                        case 0: path.move(to: CGPoint(x: box.minX, y: box.maxY)); path.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
                        case 1: path.addRect(box)
                        default:
                            path.move(to: box.origin); path.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
                            path.move(to: CGPoint(x: box.maxX, y: box.minY)); path.addLine(to: CGPoint(x: box.minX, y: box.maxY))
                        }
                        canvas.stroke(path, with: .color(line), lineWidth: 2)
                    }
                    .frame(width: 18, height: 18).background(.white).overlay { Rectangle().strokeBorder(line, lineWidth: 1.6) }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(color)
            Rectangle().fill(line).frame(height: 2.4)
            content()
        }
        .overlay { Rectangle().strokeBorder(line, lineWidth: 2.4) }
        .background { Rectangle().fill(line).offset(x: 7, y: 7) }
    }
}

private struct Pointer: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    func path(in rect: CGRect) -> Path {
        let points: [(CGFloat, CGFloat)] = [(0, 0), (0, 0.82), (0.27, 0.62), (0.46, 1), (0.66, 0.92), (0.48, 0.56), (0.86, 0.56)]
        return Path { path in
            for (index, point) in points.enumerated() {
                let place = CGPoint(x: rect.minX + point.0 * rect.width, y: rect.minY + point.1 * rect.height)
                index == 0 ? path.move(to: place) : path.addLine(to: place)
            }
            path.closeSubpath()
        }
    }
}
