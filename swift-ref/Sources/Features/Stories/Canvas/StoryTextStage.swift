import SwiftUI
import UIKit

/// Writes words over the dimmed story. They look here as they will look there.
struct StoryTextStage: View {
    @Binding var text: StoryText
    let zoom: CGFloat
    let done: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea().onTapGesture(perform: done).accessibilityHidden(true)
            VStack(spacing: 0) {
                StoryWritingField(text: $text, zoom: zoom)
                    .overlay {
                        if text.words.isEmpty {
                            Text(tr("stories.composer.textPlaceholder"))
                                .font(Font(StoryType.font(text.face, size: text.size * zoom) as CTFont))
                                .foregroundStyle(.white.opacity(0.4))
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .overlay(alignment: .leading) {
                        StoryWidthSlider(value: $text.size, range: StoryText.sizes, label: tr("stories.editor.textSize"))
                            .padding(.leading, 2)
                    }
                faces
                StoryColorRow(color: $text.color).padding(.bottom, OnvoSpacing.sm)
            }
        }
        .keepsKeyboard()
        .transition(.opacity)
    }

    private var faces: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: OnvoSpacing.sm) {
                ForEach(StoryText.Face.allCases) { face in
                    let isOn = face == text.face
                    Button {
                        Haptics.play(.select)
                        text.face = face
                    } label: {
                        Text(tr("stories.editor.face." + face.rawValue))
                            .font(Font(StoryType.font(face, size: 17) as CTFont))
                            .foregroundStyle(isOn ? OnvoColor.ink : .white)
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .background(isOn ? Color.white : .white.opacity(0.16), in: Capsule())
                            .touchHeight(from: 38)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// A text view of the system with the plate of a story behind its lines.
private struct StoryWritingField: UIViewRepresentable {
    @Binding var text: StoryText
    let zoom: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> StoryWritingView {
        let view = StoryWritingView(zoom: zoom)
        view.field.delegate = context.coordinator
        view.show(text)
        return view
    }

    func updateUIView(_ view: StoryWritingView, context: Context) {
        context.coordinator.owner = self
        view.show(text)
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var owner: StoryWritingField

        init(_ owner: StoryWritingField) { self.owner = owner }

        func textViewDidChange(_ field: UITextView) {
            // Letters that are still being composed, as in Chinese, must not be touched.
            if field.markedTextRange == nil, field.text.count > StoryText.longest { field.text = String(field.text.prefix(StoryText.longest)) }
            owner.text.words = field.text
        }
    }
}

private final class StoryWritingView: UIView {
    let field: UITextView
    private let typesetter: StoryTypesetter
    private let zoom: CGFloat
    private var shown: StoryText?

    init(zoom: CGFloat) {
        self.zoom = zoom
        typesetter = StoryTypesetter(width: StoryType.width * zoom)
        typesetter.layout.zoom = zoom
        field = UITextView(frame: .zero, textContainer: typesetter.container)
        super.init(frame: .zero)
        field.backgroundColor = .clear
        field.textContainerInset = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        field.showsVerticalScrollIndicator = false
        field.alwaysBounceVertical = false
        field.contentInsetAdjustmentBehavior = .never
        field.keyboardAppearance = .dark
        field.tintColor = UIColor(hex: 0xC1FB55)
        field.accessibilityLabel = tr("stories.editor.text")
        addSubview(field)
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { field.becomeFirstResponder() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = StoryType.width * zoom + 32
        field.frame = CGRect(x: (bounds.width - width) / 2, y: 0, width: width, height: bounds.height)
        center()
    }

    func show(_ text: StoryText) {
        guard text != shown else { return }
        let isRestyled = shown.map { old in
            var old = old
            old.words = text.words
            return old != text || TextDirection.isRTL(shown?.words ?? "") != TextDirection.isRTL(text.words)
        } ?? true
        shown = text
        let attributes = StoryType.attributes(of: text, zoom: zoom)
        if field.text != text.words { typesetter.storage.setAttributedString(NSAttributedString(string: text.words, attributes: attributes)) }
        if isRestyled {
            typesetter.storage.setAttributes(attributes, range: NSRange(location: 0, length: typesetter.storage.length))
            typesetter.layout.plate = StoryType.plate(of: text)
            typesetter.layout.halo = StoryType.halo(of: text, zoom: zoom)
        }
        field.typingAttributes = attributes
        // The plate reaches over the line that has changed.
        typesetter.layout.invalidateDisplay(forCharacterRange: NSRange(location: 0, length: typesetter.storage.length))
        center()
    }

    /// The words stand in the middle until they fill the room.
    private func center() {
        typesetter.layout.ensureLayout(for: typesetter.container)
        let height = typesetter.layout.usedRect(for: typesetter.container).height + 24
        let top = max(0, (field.bounds.height - height) / 2)
        if abs(field.contentInset.top - top) > 0.5 {
            field.contentInset.top = top
            field.contentOffset.y = -top
        }
    }
}
