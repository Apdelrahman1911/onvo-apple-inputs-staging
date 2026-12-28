import SwiftUI

/// Chooses who to write to. A tap opens the chat, and nothing is sent.
struct NewMessageSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var people: PeoplePickerModel?
    @State private var isGroup = false

    var body: some View {
        Group {
            if isGroup {
                GroupEditorSheet(mode: .create)
            } else if let people {
                page(people)
            } else {
                Color.clear
            }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { if people == nil { people = PeoplePickerModel(inbox: model.inbox, relationships: model.session.people) } }
    }

    private func page(_ people: PeoplePickerModel) -> some View {
        @Bindable var people = people
        return VStack(spacing: 0) {
            SheetHeader(tr("inbox.list.new"))
            SearchField(text: $people.query, prompt: tr("inbox.group.search"), isLoading: people.isSearching, focusesOnAppear: true)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.sm)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if people.found == nil { newGroup }
                    PeopleChoices(people: people) { person in
                        PersonRow(person: person, onOpen: { write(to: person) })
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .readableWidth()
        .task { await people.start() }
    }

    private var newGroup: some View {
        Button { withOnvoAnimation(OnvoMotion.layout) { isGroup = true } } label: {
            HStack(spacing: OnvoSpacing.md) {
                Icon(.personPlus, filled: true, size: 22)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(OnvoColor.onAction)
                    .frame(width: 44, height: 44)
                    .background(OnvoColor.action, in: Circle())
                Text(tr("inbox.list.newGroup")).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                Spacer(minLength: 0)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(.vertical, 6)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private func write(to person: Author) {
        Haptics.play(.select)
        dismiss()
        router.show(.direct(ChatPeer(person)))
    }
}

#if DEBUG
#Preview("New message") {
    Color.clear.sheet(isPresented: .constant(true)) { NewMessageSheet() }.previewsApp()
}
#endif
