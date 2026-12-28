import SwiftUI

/// Who plays together, and what rooms remember.
struct PlayersEditor: View {
    let model: ProjectModel
    @State private var showsAdvanced = false
    @State private var showsProblems = false

    var body: some View {
        ProjectEditor(title: tr("studio.section.players"), model: model, check: check) {
            if let form = model.form {
                EditorPart(title: tr("studio.players.mode")) {
                    SegmentedPills(selection: isOnline, choices: [Choice(false, tr("studio.players.mode.solo"), icon: .person),
                                                                  Choice(true, tr("studio.players.mode.multi"), icon: .people)],
                                   fullWidth: true, label: tr("studio.players.mode"))
                }
                if form.isOnline {
                    GroupedSection(isRaised: true) {
                        CountRow(title: tr("studio.players.capacity"), value: form.capacity, range: GameLimits.onlineCapacity) { count in
                            model.edit { $0.form.setCapacity(count) }
                        }
                        CountRow(title: tr("studio.players.minimum"), value: form.minPlayers, range: 1...form.capacity) { count in
                            model.edit { $0.form.minPlayers = count }
                        }
                    }
                }
                GroupedSection(isRaised: true) {
                    ToggleRow(tr("studio.players.guests"), detail: tr(form.allowsGuests ? "studio.players.guests.on" : "studio.players.guests.off"),
                              isOn: model.binding(\.allowsGuests))
                }
                if form.isOnline { advanced(form) }
            }
        }
        .onvoAnimation(value: model.form?.isOnline)
        .onvoAnimation(value: model.form?.collections.count)
    }

    private var isOnline: Binding<Bool> {
        Binding { model.form?.isOnline ?? false } set: { value in model.edit { $0.form.setOnline(value) } }
    }

    // MARK: Advanced

    private func advanced(_ form: ListingForm) -> some View {
        DisclosureGroup(isExpanded: $showsAdvanced) {
            VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                GroupedSection(isRaised: true) {
                    ToggleRow(tr("studio.players.hostSave"), detail: tr("studio.players.hostSave.note"), isOn: model.binding(\.startsFromHostSave))
                }
                EditorPart(title: tr("studio.players.data"), note: tr("studio.players.data.note")) {
                    ForEach(form.collections) { collection in
                        CollectionCard(collection: collection, problem: problem(of: collection, in: form)) { changed in
                            model.edit { edits in
                                guard let index = edits.form.collections.firstIndex(where: { $0.id == changed.id }) else { return }
                                // Equal ignores the ID, which is only for the screen.
                                edits.form.collections[index] = changed
                            }
                        } remove: {
                            model.edit { $0.form.collections.removeAll { $0.id == collection.id } }
                        }
                    }
                    if form.collections.count < RoomCollection.limit {
                        OnvoButton(tr("studio.players.data.add"), icon: .plus, kind: .secondary, size: .small) {
                            model.edit { $0.form.collections.append(RoomCollection(name: "", write: RoomCollection.Writer.owner.rawValue)) }
                        }
                    }
                }
            }
            .padding(.top, OnvoSpacing.md)
        } label: {
            Text(tr("studio.players.advanced")).onvoFont(.headline).foregroundStyle(OnvoColor.text).frame(minHeight: OnvoSize.touch)
        }
        .tint(OnvoColor.textTertiary)
    }

    private func problem(of collection: RoomCollection, in form: ListingForm) -> String? {
        if form.problems.contains(.sameCollection(collection.id)) { return tr("studio.players.data.duplicate") }
        guard form.problems.contains(.collectionName(collection.id)), showsProblems || !collection.name.isEmpty else { return nil }
        return tr("studio.players.data.name.hint")
    }

    private func check() -> Bool {
        let isBad = (model.form?.problems ?? []).contains { if case .noName = $0 { false } else { true } }
        guard isBad else { return true }
        showsAdvanced = true
        showsProblems = true
        return false
    }
}

private struct CountRow: View {
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let change: (Int) -> Void

    var body: some View {
        Stepper(value: Binding { value } set: { change($0) }, in: range) {
            HStack {
                Text(title).onvoFont(.callout).foregroundStyle(OnvoColor.text)
                Spacer(minLength: OnvoSpacing.sm)
                Text(verbatim: "\(value)").onvoFont(.headline).foregroundStyle(OnvoColor.text).monospacedDigit().contentTransition(.numericText())
            }
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, OnvoSpacing.sm)
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// One kind of room data: its name and who may change it.
private struct CollectionCard: View {
    let collection: RoomCollection
    let problem: String?
    let change: (RoomCollection) -> Void
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            OnvoTextField(tr("studio.players.data.name"), text: name, error: problem, isLatin: true)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            HStack {
                Menu {
                    Picker(tr("studio.players.data.access"), selection: writer) {
                        ForEach(RoomCollection.Writer.allCases, id: \.rawValue) { Text(words($0.rawValue)).tag($0.rawValue) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(words(collection.write)).onvoFont(.label)
                        Icon(.chevronDown, size: 16)
                    }
                    .foregroundStyle(OnvoColor.text)
                    .frame(minHeight: OnvoSize.touch)
                }
                .accessibilityLabel(tr("studio.players.data.access"))
                .accessibilityValue(words(collection.write))
                Spacer()
                IconButton(.trash, label: tr("studio.players.data.remove"), action: remove)
            }
        }
        .padding(OnvoSpacing.lg)
        .cardSurface(radius: OnvoRadius.xxl, isRaised: true)
    }

    private var name: Binding<String> {
        Binding { collection.name } set: { text in
            var next = collection
            // Too long is marked below the field. Cutting here would leave the letters on screen.
            next.name = text
            change(next)
        }
    }

    private var writer: Binding<String> {
        Binding { collection.write } set: { rule in
            var next = collection
            next.write = rule
            change(next)
        }
    }

    private func words(_ rule: String) -> String {
        RoomCollection.Writer(rawValue: rule) == nil ? rule : tr("studio.players.data.\(rule)")
    }
}

#if DEBUG
#Preview("Players") {
    Color.clear.sheet(isPresented: .constant(true)) { PlayersEditor(model: ProjectSamples.model) }.previewsApp()
}
#endif
