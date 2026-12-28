import SwiftUI

/// How the player shows the game: the frame around it, the way the phone is held, the mouse.
struct DisplayEditor: View {
    let model: ProjectModel

    var body: some View {
        ProjectEditor(title: tr("studio.section.display"), model: model) {
            if let form = model.form {
                GroupedSection(tr("studio.display.layout"), isRaised: true) {
                    ForEach(GamePlayerOptions.Layout.allCases, id: \.self) { layout in
                        ActionRow(tr("studio.display.layout.\(layout.rawValue)"), accessory: form.layout == layout ? .check : .none) {
                            Haptics.play(.select)
                            model.edit { $0.form.layout = layout }
                        }
                    }
                }
                EditorPart(title: tr("studio.display.orientation")) {
                    SegmentedPills(selection: model.binding(\.orientation),
                                   choices: GamePlayerOptions.Orientation.allCases.map { Choice($0, tr("games.info.orientation.\($0.rawValue)")) },
                                   fullWidth: true, label: tr("studio.display.orientation"))
                }
                GroupedSection(footer: tr("studio.display.note"), isRaised: true) {
                    ToggleRow(tr("studio.display.mouse"), detail: tr("studio.display.mouse.note"), icon: .computer, isOn: model.binding(\.usesMouse))
                }
            }
        }
    }
}

#if DEBUG
#Preview("Display") {
    Color.clear.sheet(isPresented: .constant(true)) { DisplayEditor(model: ProjectSamples.model) }.previewsApp()
}
#endif
