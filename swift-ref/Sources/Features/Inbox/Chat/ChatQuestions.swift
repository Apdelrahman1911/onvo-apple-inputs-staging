import SwiftUI

/// What a chat asks before something that can not be taken back.
enum ChatQuestion {
    case unsend(ChatLine), block, leave
}

struct ChatQuestions: ViewModifier {
    @Binding var question: ChatQuestion?
    let chat: ChatModel
    let composer: ComposerState?
    private var people = PeopleActions()
    private var groups = GroupActions()

    init(question: Binding<ChatQuestion?>, chat: ChatModel, composer: ComposerState?) {
        _question = question
        self.chat = chat
        self.composer = composer
    }

    func body(content: Content) -> some View {
        content.alert(title, isPresented: Binding { question != nil } set: { if !$0 { question = nil } }, presenting: question) { question in
            Button(button(question), role: .destructive) { perform(question) }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(message($0)) }
    }

    private var title: String {
        switch question {
        case .unsend: tr("inbox.message.unsendTitle")
        case .block: tr("postMenu.block", ["username": chat.person?.username ?? ""])
        case .leave: tr("inbox.group.leave")
        case nil: ""
        }
    }

    private func button(_ question: ChatQuestion) -> String {
        switch question {
        case .unsend: tr("sent.unsend")
        case .block: tr("profile.block")
        case .leave: tr("inbox.group.leave")
        }
    }

    private func message(_ question: ChatQuestion) -> String {
        switch question {
        case .unsend: tr("inbox.message.unsendText")
        case .block: tr("inbox.chat.blockText")
        case .leave: GroupActions.warning(chat.leaving)
        }
    }

    private func perform(_ question: ChatQuestion) {
        switch question {
        case .unsend(let line):
            composer?.removed(line.message.id)
            Task { await chat.change(line, .unsend) }
        case .block:
            guard let person = chat.person else { return }
            Haptics.play(.warning)
            Task { await people.setBlocked(true, person) }
        case .leave: Task { await groups.leave(chat) }
        }
    }
}
