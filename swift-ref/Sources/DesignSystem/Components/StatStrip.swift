import SwiftUI

/// Facts side by side in equal columns with a hairline between them: a value and what it counts.
struct StatStrip: View {
    struct Item: Identifiable {
        enum Value {
            case text(String, icon: OnvoIcon? = nil, tint: Color? = nil)
            case icon(OnvoIcon)
        }

        let id: String
        let value: Value
        let label: String
        var spoken: String?
        var action: (() -> Void)?
    }

    let items: [Item]
    /// Large numbers on the blurred colors of a picture, without lines between them.
    var isProminent = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            // Two next to each other are as many as large text leaves room for.
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: OnvoSpacing.md) {
                ForEach(items) { StatCell(item: $0, isProminent: isProminent) }
            }
        } else {
            HStack(spacing: 0) {
                ForEach(items) { item in
                    if !isProminent, item.id != items.first?.id {
                        Rectangle().fill(OnvoColor.hairline).frame(width: 1, height: 26).accessibilityHidden(true)
                    }
                    StatCell(item: item, isProminent: isProminent)
                }
            }
        }
    }
}

/// One value and what it counts.
struct StatCell: View {
    let item: StatStrip.Item
    var isProminent = false

    var body: some View {
        if let action = item.action {
            Button(action: action) { face }.buttonStyle(.pressable)
        } else {
            face
        }
    }

    private var face: some View {
        VStack(spacing: 2) {
            value(item.value).frame(minHeight: isProminent ? 26 : 24)
            Text(verbatim: item.label)
                .onvoFont(isProminent ? .meta : .caption)
                .foregroundStyle(isProminent ? OnvoColor.glowText : OnvoColor.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: OnvoSize.touch)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.spoken ?? item.label)
    }

    @ViewBuilder
    private func value(_ value: StatStrip.Item.Value) -> some View {
        switch value {
        case .text(let text, let icon, let tint):
            HStack(spacing: 4) {
                if let icon { Icon(icon, filled: true, size: 16).foregroundStyle(tint ?? OnvoColor.text) }
                Text(verbatim: text)
                    .onvoFont(isProminent ? .title2 : .headline)
                    .foregroundStyle(OnvoColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.numericText())
            }
        case .icon(let icon):
            Icon(icon, filled: true, size: 20).foregroundStyle(OnvoColor.text)
        }
    }
}
