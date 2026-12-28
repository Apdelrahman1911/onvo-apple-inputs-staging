import SwiftUI

/// The sheets and questions that a post can open. A page has one for all of its posts, so a
/// card that scrolls away or is removed does not take its open sheet along.
@MainActor @Observable
final class PostDesk {
    enum Sheet: Identifiable {
        case quote(Message)
        case edit(Message)
        case reactions(InteractionsRequest)
        case share(ShareItem)

        var id: String {
            switch self {
            case .quote(let message): "quote/\(message.id)"
            case .edit(let message): "edit/\(message.id)"
            case .reactions(let request): "reactions/\(request.id)"
            case .share(let item): "share/\(item.id)"
            }
        }
    }

    var sheet: Sheet?
    var deleting: Message?
    var blocking: Author?
}

private struct PostDeskKey: EnvironmentKey {
    static let defaultValue: PostDesk? = nil
}

extension EnvironmentValues {
    var postDesk: PostDesk? {
        get { self[PostDeskKey.self] }
        set { self[PostDeskKey.self] = newValue }
    }
}

extension View {
    /// Put it around a page with posts. Inside another one it does nothing.
    func postDesk() -> some View { modifier(PostDeskHost()) }

    /// For a page that has to know whether one of the sheets is open.
    func postDesk(_ desk: PostDesk) -> some View {
        modifier(PostDeskDialogs(desk: desk)).environment(\.postDesk, desk)
    }
}

private struct PostDeskHost: ViewModifier {
    @Environment(\.postDesk) private var outer
    @State private var desk = PostDesk()

    @ViewBuilder
    func body(content: Content) -> some View {
        if outer != nil {
            content
        } else {
            content.postDesk(desk)
        }
    }
}

private struct PostDeskDialogs: ViewModifier {
    @Bindable var desk: PostDesk
    private var commands = PostCommands()

    init(desk: PostDesk) { self.desk = desk }

    func body(content: Content) -> some View {
        content
            .sheet(item: $desk.sheet) { sheet in
                switch sheet {
                case .quote(let message): QuoteSheet(message: message)
                case .edit(let message): EditSheet(message: message)
                case .reactions(let request): InteractionsSheet(request: request)
                case .share(let item): ShareSheet(item: item)
                }
            }
            .confirmsBlock($desk.blocking)
            .alert(deleteTitle, isPresented: isDeleting, presenting: desk.deleting) { message in
                Button(tr("confirm.delete"), role: .destructive) { commands.delete(message) }
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: { message in
                Text(deleteText(message))
            }
    }

    private var isDeleting: Binding<Bool> {
        Binding(get: { desk.deleting != nil }, set: { if !$0 { desk.deleting = nil } })
    }

    private var deleteTitle: String {
        tr(desk.deleting?.isComment == true ? "feed.delete.reply.title" : "confirm.deletePostTitle")
    }

    private func deleteText(_ message: Message) -> String {
        if message.isComment { return tr("feed.delete.reply.text") }
        return tr(message.question == nil ? "feed.delete.post.text" : "confirm.deletePostBody")
    }
}
