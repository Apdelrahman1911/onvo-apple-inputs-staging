import SwiftUI

/// The sheets of the viewer. They lie over the paused story, so they do not go through the
/// router, which would close it.
enum StorySheet: Identifiable {
    case menu(Story)
    case comments(Story)
    case activity(Story, StoryActivityModel.List)
    case share(Story)
    case caption(Story)
    case manage(Story, GameRef)
    case report(Story)

    var id: String {
        switch self {
        case .menu: "menu"
        case .comments: "comments"
        case .activity: "activity"
        case .share: "share"
        case .caption: "caption"
        case .manage: "manage"
        case .report: "report"
        }
    }
}

struct StorySheetContent: View {
    let sheet: StorySheet
    let actions: StoryActions
    @Environment(AppModel.self) private var app
    @Environment(StoryTray.self) private var tray
    @State private var afterManaging: (() -> Void)?

    var body: some View {
        Group {
            switch sheet {
            case .menu(let story): StoryMenuSheet(story: story, isOver: tray.isOver(story), actions: actions)
            case .comments(let story):
                StoryCommentsSheet(story: story, asMember: actions.asMember, model: StoryCommentsModel(
                    storyID: story.id, me: app.status?.user.id, isClosed: tray.isOver(story), api: app.api, requests: tray.requests))
            case .activity(let story, let list):
                StoryActivitySheet(storyID: story.id, list: list, share: { actions.open(.share(story)) },
                                   model: StoryActivityModel(storyID: story.id, api: app.api, requests: tray.requests))
            case .share(let story): StoryShareSheet(story: story)
            case .caption(let story): StoryCaptionEditor(story: story)
            case .manage(let story, let game):
                ManageInviteSheet(ref: game, title: game.title ?? "", source: .story(story.id)) { afterManaging = $0 }
            case .report(let story): ReportSheet(target: ReportTarget(kind: .story, id: story.id))
            }
        }
        .onDisappear { afterManaging?() }
    }
}

/// What can be done with a story. A sheet of its own instead of a menu, because the story has to
/// know how long it is open.
private struct StoryMenuSheet: View {
    let story: Story
    let isOver: Bool
    let actions: StoryActions
    @Environment(AppModel.self) private var app
    @Environment(StoryTray.self) private var tray
    @Environment(MembershipStore.self) private var membership
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 320

    private var isOwn: Bool { story.user.id == app.status?.user.id }
    private var canAdd: Bool { isOwn && !tray.publisher.isBusy && !membership.storyPlaces(live: tray.own(story.user.id).count).isFull }

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.lg) {
                if canAdd {
                    GroupedSection(isRaised: true) {
                        ActionRow(tr("stories.row.add"), icon: .storyAdd) { app.router.present(.composeStory(StoryDraft())) }
                    }
                }
                // An address of a story that has ended leads nowhere, and its words can not be changed.
                if !isOwn || !isOver {
                    GroupedSection(isRaised: true) {
                        if !isOver { ActionRow(tr("stories.viewer.share"), icon: .share) { actions.open(.share(story)) } }
                        if isOwn {
                            ActionRow(tr("stories.edit"), icon: .pencil) { actions.open(.caption(story)) }
                            if let game = story.game, game.kind != .game {
                                ActionRow(tr("invite.manage"), icon: .people) { actions.open(.manage(story, game)) }
                            }
                        } else {
                            ActionRow(tr("stories.viewer.profile"), icon: .person, action: actions.profile)
                        }
                    }
                }
                if isOwn {
                    GroupedSection(isRaised: true) {
                        ActionRow(tr("stories.delete"), icon: .trash, isDestructive: true, action: actions.delete)
                    }
                } else {
                    GroupedSection(isRaised: true) {
                        ActionRow(tr("stories.viewer.report"), icon: .flag, isDestructive: true) {
                            // The answer of a guest comes after the viewer is gone, so the router opens the form.
                            guard app.isMember else {
                                let target = ReportTarget(kind: .story, id: story.id)
                                return app.router.asMember(.general) { [router = app.router] in router.present(.report(target)) }
                            }
                            actions.open(.report(story))
                        }
                        if app.isMember {
                            ActionRow(tr("postMenu.block", ["username": story.user.username]), icon: .ban, isDestructive: true,
                                      action: actions.block)
                        }
                    }
                }
                GroupedSection(isRaised: true) {
                    ActionRow(tr("stories.viewer.close"), icon: .close, action: actions.close)
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.xl)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}

extension View {
    /// Asks before deleting the own story, then takes it away at once.
    /// - Parameter onStart: before the server answers. A refused story comes back to the row.
    func confirmsStoryDeletion(_ story: Binding<Story?>, onStart: @escaping () -> Void = {}) -> some View {
        modifier(StoryDeletion(story: story, onStart: onStart))
    }
}

private struct StoryDeletion: ViewModifier {
    @Binding var story: Story?
    let onStart: () -> Void
    @Environment(StoryTray.self) private var tray
    @Environment(ToastCenter.self) private var toasts

    func body(content: Content) -> some View {
        content.alert(tr("stories.deleteConfirmTitle"), isPresented: Binding(get: { story != nil }, set: { if !$0 { story = nil } }),
                      presenting: story) { story in
            Button(tr("stories.delete"), role: .destructive) {
                onStart()
                Task { [tray, toasts] in
                    do {
                        try await tray.delete(story.id)
                    } catch {
                        toasts.error(tr("stories.deleteError"))
                    }
                }
            }
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("stories.deleteConfirmBody"))
        }
    }
}
