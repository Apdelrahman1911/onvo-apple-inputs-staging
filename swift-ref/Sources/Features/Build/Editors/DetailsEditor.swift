import SwiftUI

/// Name and description in both languages, the category and the languages inside the game.
struct DetailsEditor: View {
    let model: ProjectModel
    @State private var language: ListingLanguage
    @State private var showsProblems = false
    @State private var isRemoving = false

    /// - Parameter language: opens this text, for an issue of the review.
    init(model: ProjectModel, language: ListingLanguage?) {
        self.model = model
        _language = State(initialValue: language ?? model.form?.mainLanguage ?? .en)
    }

    var body: some View {
        ProjectEditor(title: tr("studio.section.listing"), model: model, check: check) {
            if let form = model.form {
                texts(form)
                EditorPart(title: tr("studio.listing.category")) {
                    FlowLayout(spacing: 8, lineSpacing: 8, alignment: .leading) {
                        ForEach(GameCategory.allCases, id: \.self) { category in
                            Chip(tr(category.titleKey), isOn: form.category == category) {
                                Haptics.play(.select)
                                model.edit { $0.form.category = category }
                            }
                        }
                    }
                }
                EditorPart(title: tr("studio.listing.languages"), note: tr("studio.listing.languages.note")) {
                    GroupedSection(isRaised: true) {
                        ForEach(ListingLanguage.allCases) { ToggleRow(tr("games.language.\($0.rawValue)"), isOn: speaks($0)) }
                    }
                }
            }
        }
        .confirmationDialog(tr("studio.listing.language.remove"), isPresented: $isRemoving, titleVisibility: .visible) {
            Button(tr("studio.listing.language.remove"), role: .destructive) {
                model.edit { $0.form[language] = ListingForm.Words() }
                language = model.form?.mainLanguage ?? language
            }
            Button(tr("studio.confirm.cancel"), role: .cancel) {}
        } message: {
            Text(tr("studio.listing.language.remove.body", ["language": name(language)]))
        }
    }

    // MARK: Texts

    @ViewBuilder
    private func texts(_ form: ListingForm) -> some View {
        let isMain = language == form.mainLanguage
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                SegmentedPills(selection: $language, choices: ListingLanguage.allCases.map { option in
                    Choice(option, option != form.mainLanguage && form[option].isBlank
                        ? tr("studio.listing.language.add", ["language": name(option)]) : name(option))
                }, fullWidth: true, label: tr("studio.listing.language"))
                Hint(tr(isMain ? "studio.listing.language.default" : form[language].isBlank ? "studio.listing.language.note"
                    : "studio.listing.language.translation"))
            }
            // Each language keeps its own field, so the text of one never shows up in the other.
            Group {
                ClippedField(label: tr("studio.listing.name"), prompt: tr("studio.listing.name.placeholder"), limit: GameLimits.title,
                             value: model.binding(\.[language].title), error: nameProblem(form), isArabic: language == .ar)
                ClippedField(label: tr("studio.listing.description"), prompt: tr("studio.listing.description.placeholder"),
                             limit: GameLimits.description, value: model.binding(\.[language].description), isLong: true, isArabic: language == .ar)
            }
            .id(language)
            if !isMain, !form[language].isBlank {
                FlowLayout(spacing: 8, lineSpacing: 8, alignment: .leading) {
                    if !form[language].isBlankTitle {
                        OnvoButton(tr("studio.listing.language.makeDefault"), kind: .secondary, size: .small) {
                            Haptics.play(.select)
                            model.edit { $0.form.makeMain(language) }
                        }
                    }
                    OnvoButton(tr("studio.listing.language.remove"), kind: .plain, size: .small) { isRemoving = true }
                }
            }
        }
    }

    private func name(_ language: ListingLanguage) -> String { tr("games.language.\(language.rawValue)") }

    private func nameProblem(_ form: ListingForm) -> String? {
        guard showsProblems, form.problems.contains(.noName(language)) else { return nil }
        return tr(language == .ar ? "studio.listing.name.missingArabic" : "studio.listing.name.missingEnglish")
    }

    private func check() -> Bool {
        for case .noName(let missing) in model.form?.problems ?? [] {
            language = missing
            showsProblems = true
            return false
        }
        return true
    }

    private func speaks(_ language: ListingLanguage) -> Binding<Bool> {
        Binding { model.form?.languages.contains(language) ?? false } set: { isOn in
            model.edit { if isOn { $0.form.languages.insert(language) } else { $0.form.languages.remove(language) } }
        }
    }
}

/// A field that stops at the limit of the server, which counts an emoji as two or more.
struct ClippedField: View {
    let label: String
    let prompt: String
    let limit: Int
    @Binding var value: String
    var error: String?
    var isLong = false
    var isArabic = false
    /// Its own copy: a field does not notice when a binding refuses a letter.
    @State private var text: String

    init(label: String, prompt: String, limit: Int, value: Binding<String>, error: String? = nil, isLong: Bool = false,
         isArabic: Bool = false) {
        self.label = label
        self.prompt = prompt
        self.limit = limit
        _value = value
        self.error = error
        self.isLong = isLong
        self.isArabic = isArabic
        _text = State(initialValue: value.wrappedValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.text).accessibilityHidden(true)
                Spacer(minLength: OnvoSpacing.sm)
                CharacterCount(text.apiLength, limit: limit)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr("studio.listing.counter", ["count": text.apiLength, "limit": limit]))
            }
            TextField(prompt, text: $text, axis: .vertical)
                .lineLimit(isLong ? 5...14 : 1...3)
                .environment(\.layoutDirection, isArabic ? .rightToLeft : .leftToRight)
                .onvoFont(.body)
                .foregroundStyle(OnvoColor.text)
                .tint(OnvoColor.accent)
                .accessibilityLabel(label)
                .accessibilityHint(error ?? "")
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
                .overlay {
                    if error != nil { RoundedRectangle.onvo(OnvoRadius.xl).strokeBorder(OnvoColor.danger, lineWidth: 1.5) }
                }
            if let error { Hint(error, icon: .alert, tone: .danger) }
        }
        .onChange(of: text) { _, typed in
            // A name has one line. Return and pasted breaks become spaces.
            let line = isLong ? typed : typed.replacingOccurrences(of: "\n", with: " ")
            let kept = line.clipped(toAPILength: limit)
            if kept != typed { text = kept }
            if value != kept { value = kept }
        }
        .onChange(of: value) { _, new in if new != text { text = new } }
    }
}

#if DEBUG
#Preview("Details") {
    Color.clear.sheet(isPresented: .constant(true)) { DetailsEditor(model: ProjectSamples.model, language: nil) }.previewsApp()
}
#Preview("Arabic, large") {
    Color.clear.sheet(isPresented: .constant(true)) { DetailsEditor(model: ProjectSamples.model, language: .ar) }
        .previewsApp().environment(\.layoutDirection, .rightToLeft).environment(\.dynamicTypeSize, .accessibility3)
}
#endif
