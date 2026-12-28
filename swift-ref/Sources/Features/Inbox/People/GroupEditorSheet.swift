import SwiftUI

/// Makes a group, or adds people to one.
///
///     .sheet(isPresented: $isAdding) { GroupEditorSheet(mode: .add(to: group, onAdded: reload)) }
struct GroupEditorSheet: View {
    enum Mode {
        /// Opens the new group when it is there.
        case create
        case add(to: ChatGroup, onAdded: () -> Void)
    }

    let mode: Mode
    @Environment(AppModel.self) private var model
    @State private var editor: GroupEditorModel?

    var body: some View {
        Group {
            if let editor { GroupEditorPage(editor: editor) } else { Color.clear }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            if editor == nil { editor = GroupEditorModel(mode: mode, inbox: model.inbox, relationships: model.session.people) }
        }
    }
}

private struct GroupEditorPage: View {
    @Bindable var editor: GroupEditorModel
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr(editor.isNew ? "inbox.list.newGroup" : "inbox.group.add"),
                        subtitle: tr(editor.isNew ? "inbox.group.createHint" : "inbox.group.addHint"))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    fields.padding(.vertical, OnvoSpacing.sm)
                    PeopleChoices(people: editor.people, hint: tr("inbox.group.noPeople")) { person in
                        PickRow(person: person, isPicked: editor.isPicked(person), isEnabled: editor.canToggle(person)) { editor.toggle(person) }
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .readableWidth()
        .allowsHitTesting(!editor.isSending)
        .bottomActionBar { bar }
        .interactiveDismissDisabled(editor.isSending)
        .task { await editor.people.start() }
        .sensoryFeedback(.selection, trigger: editor.picked.count)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            if editor.isNew {
                OnvoTextField(tr("inbox.group.name"), text: $editor.name, limit: ChatGroup.maxNameLength)
            }
            SearchField(text: Bindable(editor.people).query, prompt: tr("inbox.group.search"), isLoading: editor.people.isSearching)
            if !editor.picked.isEmpty {
                FlowLayout(spacing: OnvoSpacing.sm) {
                    ForEach(editor.picked) { PickedChip(person: $0, onRemove: editor.toggle) }
                }
                .transition(.opacity)
            }
        }
        .onvoAnimation(OnvoMotion.layout, value: editor.picked)
    }

    private var bar: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if editor.wasRefused {
                Text(tr("inbox.group.addFailed"))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: OnvoSpacing.md) {
                Text(verbatim: OnvoFormat.leftToRight("\(editor.picked.count) / \(editor.most)"))
                    .onvoFont(.meta, weight: .semibold)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(editor.picked.count)))
                    .foregroundStyle(OnvoColor.textSecondary)
                    .fixedSize()
                    .accessibilityLabel(tr("inbox.group.picked", ["count": editor.picked.count, "max": editor.most]))
                OnvoButton(tr(editor.isNew ? "inbox.group.create" : "inbox.group.add"), size: .large, fullWidth: true,
                           isLoading: editor.isSending) { Task { await send() } }
                    .disabled(!editor.isReady)
            }
        }
        .onvoAnimation(value: editor.wasRefused)
    }

    private func send() async {
        do {
            guard let group = try await editor.send() else { return }
            Haptics.play(.success)
            dismiss()
            if editor.isNew { router.show(.group(id: group)) }
        } catch {
            toasts.error(tr("toast.networkError"))
        }
    }
}

private struct PickRow: View {
    let person: Author
    let isPicked: Bool
    let isEnabled: Bool
    let onTap: () -> Void

    var body: some View {
        PersonRow(person: person, onOpen: onTap) {
            Icon(isPicked ? .checkCircle : .plusCircle, filled: isPicked, size: 24)
                .foregroundStyle(isPicked ? OnvoColor.ring : OnvoColor.textTertiary)
                .contentTransition(.opacity)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        // One element with one action. Combined, the button inside would answer as well.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(person.name + ", " + OnvoFormat.leftToRight("@\(person.username)"))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onTap)
    }
}

private struct PickedChip: View {
    let person: Author
    let onRemove: (Author) -> Void

    var body: some View {
        Button { onRemove(person) } label: {
            HStack(spacing: 6) {
                Avatar(url: person.avatarUrl, name: person.name, size: 26)
                MemberName(person.name, badges: person.badgeMarks, style: .meta, weight: .semibold)
                Icon(.close, size: 13).foregroundStyle(OnvoColor.textSecondary)
            }
            .foregroundStyle(OnvoColor.text)
            .padding(.leading, 5)
            .padding(.trailing, 12)
            .frame(minHeight: 36)
            .background(OnvoColor.fill, in: Capsule())
            .frame(minHeight: OnvoSize.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(tr("inbox.group.unpick", ["name": person.name]))
    }
}

#if DEBUG
#Preview("New group") {
    Color.clear.sheet(isPresented: .constant(true)) { GroupEditorSheet(mode: .create) }.previewsApp()
}
#endif
