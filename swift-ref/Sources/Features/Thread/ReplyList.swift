import SwiftUI

/// Everything below the post: the heading, the replies, and the way to more of them.
struct ReplyList: View {
    let model: ThreadModel
    let tinted: String?
    @Binding var isAtEnd: Bool
    let onReply: (Message?) -> Void
    let onCancel: (PendingReply) -> Void

    @Environment(EngagementStore.self) private var engagement
    @Environment(\.postChanges) private var changes

    var body: some View {
        if let tree = model.tree {
            heading
            ForEach(tree.rows) { row in
                Group {
                    switch row.content {
                    case .reply(let reply):
                        ReplyRow(reply: reply, isAnswer: row.depth > 0, mention: row.mention,
                                 threadOwner: model.thread?.answer.writer, isTinted: tinted == reply.id) { onReply(reply) }
                    case .pending(let reply):
                        PendingReplyRow(reply: reply, isAnswer: row.depth > 0, mention: row.mention) {
                            engagement.threads.retry(reply, changes: changes)
                        } onCancel: { onCancel(reply) }
                    case .fold(let reply, let count, let isOpen):
                        ReplyFold(count: count, isOpen: isOpen) {
                            withOnvoAnimation { model.toggle(reply, isOpen: isOpen) }
                        }
                    }
                }
                .id(row.id)
            }
            end(tree)
        } else if model.moreFailed {
            retry
        } else {
            ReplySkeletons().padding(OnvoSpacing.page)
        }
    }

    private var heading: some View {
        let count = model.thread?.replies.count ?? 0
        return Group {
            if model.hasMore {
                Text(verbatim: "\(tr("thread.repliesHeading")) · \(OnvoFormat.leftToRight("\(count)+"))")
            } else if count > 0 {
                Text(tr("feed.thread.replies", count: count))
            }
        }
        .onvoFont(.headline)
        .foregroundStyle(OnvoColor.text)
        .accessibilityAddTraits(.isHeader)
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.lg)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private func end(_ tree: ReplyTree) -> some View {
        if tree.hidden > 0 {
            OnvoButton(tr("feed.thread.showMore", ["count": tree.hidden]), icon: .chevronDown, kind: .secondary, fullWidth: true) {
                withOnvoAnimation { model.showMore() }
            }
            .padding(OnvoSpacing.page)
        } else if model.moreFailed {
            retry
        } else if model.hasMore {
            ProgressView()
                .tint(OnvoColor.textTertiary)
                .frame(maxWidth: .infinity, minHeight: 64)
                .accessibilityLabel(tr("common.loading"))
                // A new row for every page, so that each of them asks for the next one.
                .id("more-\(model.pages)")
                .task { await model.loadMore() }
        }
        Color.clear
            .frame(height: 1)
            .onAppear { isAtEnd = true }
            .onDisappear { isAtEnd = false }
    }

    private var retry: some View {
        HStack(spacing: OnvoSpacing.md) {
            Text(tr("timeline.loadError")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            OnvoButton(tr("timeline.retry"), kind: .secondary, size: .small) { await model.loadMore() }
        }
        .frame(maxWidth: .infinity, minHeight: 72)
    }
}

struct ReplySkeletons: View {
    var body: some View {
        SkeletonList(4, spacing: OnvoSpacing.xl) {
            HStack(alignment: .top, spacing: 10) {
                SkeletonCircle(size: 34)
                VStack(alignment: .leading, spacing: 10) {
                    SkeletonLine(width: 120)
                    SkeletonText()
                }
            }
        }
    }
}
