import SwiftUI

/// The conversation: it opens at the newest message, stays there while the reader is there,
/// and never moves what somebody is reading.
struct ChatMessages: View {
    let chat: ChatModel
    /// The upper edge of the composer on the screen.
    let floor: CGFloat
    /// The keyboard is up.
    let isWriting: Bool
    @Binding var isAtEnd: Bool
    let perform: (MessageAction, ChatLine) -> Void

    /// Keeps the place when older messages come in above it.
    @State private var position: String?
    @State private var highlighted: String?
    /// The newest message when the reader went up.
    @State private var lastSeen: String?
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken

    private static let end = "end"

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    beginning
                    let scene = chat.scene
                    if let island = chat.island {
                        row(island, scene)
                        Icon(.more, size: 22)
                            .foregroundStyle(OnvoColor.textTertiary)
                            .padding(.vertical, OnvoSpacing.lg)
                    }
                    ForEach(chat.lines) { row($0, scene) }
                    Color.clear.frame(height: OnvoSpacing.md).id(Self.end)
                }
                .scrollTargetLayout()
                .readableWidth(ChatLayout.column)
                .onGeometryChange(for: Bool.self) { [floor] stack in
                    stack.frame(in: .global).maxY - floor <= ChatLayout.end
                } action: { isAtEnd = $0 }
            }
            .defaultScrollAnchor(.bottom)
            .scrollPosition(id: $position, anchor: .bottom)
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .bottomTrailing) { buttons(reader) }
            .onChange(of: chat.spot, initial: true) { if let spot = chat.spot { go(to: spot, reader) } }
            .onChange(of: chat.lines.last?.id) { arrived(reader) }
            .onChange(of: isWriting) {
                guard isWriting, isAtEnd else { return }
                Task {
                    // The keyboard has to be on its way, or the end is still where it was.
                    try? await Task.sleep(for: .milliseconds(80))
                    toEnd(reader)
                }
            }
        }
        .onChange(of: isAtEnd) { lastSeen = isAtEnd ? nil : chat.lines.last?.id }
    }

    // MARK: Rows

    @ViewBuilder
    private var beginning: some View {
        if chat.olderFailed {
            OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary, size: .small, task: { await chat.loadOlder() })
                .padding(.vertical, OnvoSpacing.lg)
        } else if chat.hasOlder {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 56)
                .accessibilityLabel(tr("dm.older"))
                .task(id: chat.lines.first?.id) {
                    // The first layout can touch the top on its way to the bottom.
                    guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
                    await chat.loadOlder()
                }
        } else {
            ChatIntro(chat: chat)
        }
    }

    private func row(_ line: ChatLine, _ scene: ChatScene) -> some View {
        MessageRow(line: line, scene: scene, author: line.isMine ? nil : chat.author(of: line.message),
                   isHighlighted: highlighted == line.id) { perform($0, line) } onQuote: { quote in
            Task { await chat.show(message: quote.id) }
        }
        .onAppear { chat.appeared(line) }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: Moving

    private func arrived(_ reader: ScrollViewProxy) {
        guard let last = chat.lines.last else { return }
        if last.entry != nil || isAtEnd { toEnd(reader) }
        if isSpoken, !last.isMine, !last.message.removed {
            let content = ChatContent(last.message)
            let words = [chat.author(of: last.message)?.name, content.text ?? content.card?.title ?? tr("dm.attachment")]
            AccessibilityNotification.Announcement(words.compactMap { $0 }.joined(separator: ", ")).post()
        }
    }

    private func toEnd(_ reader: ScrollViewProxy) {
        withOnvoAnimation(OnvoMotion.control) { reader.scrollTo(Self.end, anchor: .bottom) }
    }

    private func go(to spot: ChatModel.Spot, _ reader: ScrollViewProxy) {
        Task {
            // A message that was just loaded needs its place in the list first.
            try? await Task.sleep(for: .milliseconds(60))
            withOnvoAnimation(OnvoMotion.layout) { reader.scrollTo(spot.line, anchor: .center) }
            highlighted = spot.line
            try? await Task.sleep(for: .milliseconds(1600))
            if chat.spot == spot { highlighted = nil }
        }
    }

    private func buttons(_ reader: ScrollViewProxy) -> some View {
        GlassContainer {
            VStack(spacing: OnvoSpacing.sm) {
                if let mention = chat.mention {
                    IconButton(.mention, label: tr("inbox.chat.jumpMention"), surface: .glass) {
                        Task { await chat.show(message: mention) }
                    }
                    .transition(.scale.combined(with: .opacity))
                }
                if !isAtEnd {
                    IconButton(.arrowDown, label: tr("inbox.chat.latest"), surface: .glass, badge: chat.newer(than: lastSeen)) { toEnd(reader) }
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .padding(OnvoSpacing.md)
        .onvoAnimation(OnvoMotion.control, value: isAtEnd)
        .onvoAnimation(OnvoMotion.control, value: chat.mention)
    }
}

extension ChatModel {
    var scene: ChatScene { 
        ChatScene(viewer: viewer, isGroup: !isDirect, isOpen: isOpen, present: present, other: isDirect ? person : nil,
                  answeredAt: isDirect ? lines.last { !$0.isMine }?.message.createdAt : nil)
     }
}
