import SwiftUI

/// The lists of a page as words alone, such as Posts, Games and Answers on a profile. The open one is bright.
struct PlainTabs<Value: Hashable>: View {
    enum Arrangement {
        /// Every tab gets the same width.
        case equal
        /// Tabs start at the page margin and scroll when they do not fit.
        case leading
    }

    @Binding private var selection: Value
    private let choices: [Choice<Value>]
    private let arrangement: Arrangement
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(selection: Binding<Value>, choices: [Choice<Value>], arrangement: Arrangement = .leading) {
        _selection = selection
        self.choices = choices
        self.arrangement = arrangement
    }

    var body: some View {
        Group {
            // Equal shares get too narrow for large text.
            if arrangement == .equal && !typeSize.isAccessibilitySize {
                HStack(spacing: 0) { buttons }.padding(.horizontal, OnvoSpacing.page)
            } else {
                scrolling
            }
        }
        .onvoAnimation(OnvoMotion.fade, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private var scrolling: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: OnvoSpacing.xl) { buttons }
            }
            .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
            .onAppear { reader.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) { _, value in
                withAnimation(reduceMotion ? nil : OnvoMotion.layout) { reader.scrollTo(value, anchor: .center) }
            }
        }
    }

    private var buttons: some View {
        ForEach(choices) { choice in
            Button { selection = choice.value } label: { tab(choice) }
                .buttonStyle(.plain)
                .id(choice.value)
                .accessibilityAddTraits(choice.value == selection ? .isSelected : [])
        }
    }

    private func tab(_ choice: Choice<Value>) -> some View {
        let isSelected = choice.value == selection
        return HStack(spacing: 6) {
            if let icon = choice.icon { Icon(icon, filled: isSelected, size: 18) }
            Text(choice.title).onvoFont(.headline).lineLimit(1).minimumScaleFactor(0.8)
            if choice.count > 0 {
                Text(verbatim: ChoiceCount.text(choice.count))
                    .onvoFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.textTertiary)
            }
        }
        .foregroundStyle(isSelected ? OnvoColor.text : OnvoColor.textTertiary)
        .frame(maxWidth: arrangement == .equal ? .infinity : nil, minHeight: 46)
        .contentShape(Rectangle())
    }
}
