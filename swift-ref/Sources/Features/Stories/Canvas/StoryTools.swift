import SwiftUI

/// Colors to draw and write with. The first one opens the picker of the system, with its eyedropper.
struct StoryColorRow: View {
    @Binding var color: UInt32

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ColorPicker(tr("stories.editor.anyColor"), selection: any, supportsOpacity: false).labelsHidden().frame(width: 30, height: OnvoSize.touch)
                ForEach(StoryInkColor.palette, id: \.self) { hex in
                    let isOn = hex == color
                    Button {
                        Haptics.play(.select)
                        color = hex
                    } label: {
                        Circle().fill(Color(hex: hex))
                            .overlay { Circle().strokeBorder(.white, lineWidth: isOn ? 3.5 : 1.5) }
                            .frame(width: 28, height: 28)
                            .scaleEffect(isOn ? 1.2 : 1)
                            .frame(width: 32, height: OnvoSize.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(Text(Color(hex: hex).resolve(in: EnvironmentValues()).spoken))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .onvoAnimation(OnvoMotion.control, value: color)
    }

    private var any: Binding<Color> {
        Binding { Color(hex: color) } set: { color = UIColor($0).hex }
    }
}

private extension Color.Resolved {
    /// The system has a name for every color.
    var spoken: String { UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: 1).accessibilityName }
}

/// How thick a line or how large a text is: narrow at the foot, wide at the top.
struct StoryWidthSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    @State private var isHeld = false

    private static let height: CGFloat = 220
    private static let knob: CGFloat = 26

    private var share: CGFloat { (value - range.lowerBound) / (range.upperBound - range.lowerBound) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Wedge().fill(.white.opacity(isHeld ? 0.5 : 0.3)).frame(width: 20, height: Self.height)
            Circle().fill(.white)
                .shadow(color: .black.opacity(0.3), radius: 4, y: 1)
                .frame(width: Self.knob, height: Self.knob)
                .scaleEffect(isHeld ? 1.2 : 1)
                .offset(y: -share * (Self.height - Self.knob))
        }
        .frame(width: 40, height: Self.height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                isHeld = true
                let place = 1 - (drag.location.y - Self.knob / 2) / (Self.height - Self.knob)
                value = range.lowerBound + min(max(place, 0), 1) * (range.upperBound - range.lowerBound)
            }
            .onEnded { _ in isHeld = false })
        .animation(OnvoMotion.control, value: isHeld)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(value.rounded()))")
        .accessibilityAdjustableAction { direction in
            let step = (range.upperBound - range.lowerBound) / 10
            value = min(max(value + (direction == .increment ? step : -step), range.lowerBound), range.upperBound)
        }
    }

    private struct Wedge: Shape {
        func path(in rect: CGRect) -> Path {
            let top = rect.width / 2, foot: CGFloat = 2
            var path = Path()
            path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + top), radius: top, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addArc(center: CGPoint(x: rect.midX, y: rect.maxY - foot), radius: foot, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            path.closeSubpath()
            return path
        }
    }
}

/// The brushes, under the canvas.
struct StoryBrushBar: View {
    @Binding var pen: StoryPen

    var body: some View {
        HStack(spacing: 0) {
            ForEach(StoryStroke.Brush.allCases) { brush in
                let isOn = pen.brush == brush
                Button {
                    Haptics.play(.select)
                    pen.brush = brush
                } label: {
                    Icon(icon(of: brush), size: 25)
                        .foregroundStyle(isOn ? OnvoColor.ink : .white)
                        .frame(width: 48, height: 48)
                        .background(isOn ? Color.white : .clear, in: Circle())
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(tr("stories.editor.brush." + brush.rawValue))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .onvoAnimation(OnvoMotion.control, value: pen.brush)
    }

    private func icon(of brush: StoryStroke.Brush) -> OnvoIcon {
        switch brush {
        case .pen: .brushPen
        case .marker: .brushMarker
        case .neon: .brushNeon
        case .arrow: .arrowUpRight
        case .eraser: .eraser
        }
    }
}
