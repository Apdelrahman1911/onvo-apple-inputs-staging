#if DEBUG
import SwiftUI

/// Posts for the previews in Xcode. The app itself never shows them.
@MainActor
enum PostSamples {
    static let maya = Author(id: "8", username: "maya", displayName: "Maya", badges: ["plus"])
    static let omar = Author(id: "9", username: "omar", displayName: "عمر")

    static let all: [Message] = [
        text, question, quote,
        Message(id: "14", postId: "14", body: "Only for my followers.", visibility: "followers", author: maya, createdAt: ago(200)),
        Message(id: "15", postId: "11", parentMessageId: "11", body: "Count me in", isRoot: false, author: omar, createdAt: ago(90)),
    ]

    static let text = Message(id: "11", postId: "11", body: "Who is up for a round tonight? https://onvo.me/games", author: maya,
                              counts: .init(likes: 1240, reposts: 3, replies: 12), createdAt: ago(60))
    static let question = Message(id: "12", postId: "12", body: "منذ كنت في العاشرة، وما زلت أتعلم كل يوم.", author: omar,
                                  question: .init(id: "120", body: "When did you start making games?", createdAt: ago(4000),
                                                  senderVuse: nil, isAnonymous: true, author: .guest, mediaType: nil,
                                                  mediaUrl: nil, attachment: nil), createdAt: ago(3000))
    static let quote = Message(id: "13", postId: "13", quoteMessageId: "99", body: "This one is gone", author: maya, createdAt: ago(90_000))

    private static func ago(_ seconds: TimeInterval) -> String {
        Date().addingTimeInterval(-seconds).formatted(.iso8601)
    }
}

extension View {
    func previewsPosts() -> some View {
        let model = AppModel()
        return environment(model).environment(model.router).environment(model.toasts).environment(model.play)
            .session(model.session)
    }
}

#Preview("Cards") {
    NavigationStack {
        ScrollView {
            LazyVStack(spacing: OnvoSpacing.md) {
                ForEach(PostSamples.all) { PostCard(post: $0, context: .home) }
                PostSkeletons()
            }
            .padding(OnvoSpacing.md)
        }
    }
    .previewsPosts()
}

#Preview("Cards, large and Arabic") {
    NavigationStack {
        ScrollView {
            VStack(spacing: OnvoSpacing.md) { ForEach(PostSamples.all) { PostCard(post: $0, context: .home) } }
                .padding(OnvoSpacing.md)
        }
    }
    .environment(\.layoutDirection, .rightToLeft)
    .environment(\.dynamicTypeSize, .accessibility3)
    .previewsPosts()
}
#endif
