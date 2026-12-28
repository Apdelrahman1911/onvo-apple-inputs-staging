import SwiftUI

/// The head of an own game, like the one of its public page: what it is, where it stands, and the three things a creator
/// does most: play it, invite people to it and hand out its address.
struct ProjectHead: View {
    let desk: ProjectDesk
    let project: Project
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    /// What waits for the private link.
    @State private var waiting: Way?

    private enum Way { case invite, copy }
    private var model: ProjectModel { desk.model }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                ProjectStatusMark(status: project.status, isOnArt: true)
                Text(verbatim: StudioText.title(project)).onvoFont(.display).foregroundStyle(OnvoColor.text)
                    .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(facts).onvoFont(.callout).foregroundStyle(OnvoColor.glowText).multilineTextAlignment(.center)
            }
            if project.live != nil { StatStrip(items: numbers, isProminent: true).onvoAnimation(value: model.impact) }
            VStack(spacing: OnvoSpacing.md) {
                if project.latest == 0 { first } else { ways }
                if let work = model.work {
                    HStack(spacing: OnvoSpacing.sm) {
                        ProgressView().controlSize(.small)
                        Text(StudioText.work(work)).onvoFont(.meta).foregroundStyle(OnvoColor.glowText).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                    .transition(.opacity)
                } else if project.latest > 0, project.live == nil, project.link == nil {
                    Text(tr("studio.invite.note")).onvoFont(.meta).foregroundStyle(OnvoColor.glowText).multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onvoAnimation(value: model.work == nil)
    }

    private var facts: String {
        let version = project.latest > 0 ? StudioText.version(project.latest) : nil
        return [StudioText.players(project.listing), version].compactMap { $0 }.joined(separator: " · ")
    }

    private var numbers: [StatStrip.Item] {
        var items = [StatStrip.Item(id: "playing", value: .text(model.impact?.players.map { OnvoFormat.compact($0) } ?? "–"), label: tr("studio.stats.playing"))]
        if let card = model.card {
            items.append(.init(id: "plays", value: .text(OnvoFormat.compact(card.plays ?? 0)), label: tr("studio.stats.plays")))
            if let average = card.ratingAverage, card.ratingCount > 0 {
                items.append(.init(id: "rating", value: .text(RatingFormat.average(average), icon: .star, tint: OnvoColor.star), label: tr("studio.stats.rating")) {
                    [app, project] in app.router.open(.game(GameTarget(id: project.id, focus: .ratings)))
                })
            }
            items.append(.init(id: "replies", value: .text(OnvoFormat.compact(card.replyCount)), label: tr("studio.stats.replies")) {
                [app, project] in app.router.open(.game(GameTarget(id: project.id, focus: .replies(comment: nil))))
            })
        }
        return items
    }

    // MARK: Buttons

    private var first: some View {
        Group {
            OnvoButton(tr("studio.upload.intro"), icon: .upload, size: .large, fullWidth: true) { desk.open(.files) }.disabled(!desk.canWrite)
            Text(tr("studio.next.addBuild.body")).onvoFont(.meta).foregroundStyle(OnvoColor.glowText).multilineTextAlignment(.center)
        }
    }

    private var ways: some View {
        Group {
            OnvoButton(tr("games.play"), icon: .play, size: .large, fullWidth: true) {
                Task { await ProjectPlayer(app: app).playNewest(of: project) }
            }
            let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: OnvoSpacing.md)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
            layout {
                OnvoButton(tr("invite.title.room"), icon: .personPlus, kind: .white, fullWidth: true, isLoading: waiting == .invite) { hand(.invite) }
                OnvoButton(tr("studio.link.copy"), icon: .link, kind: .onGlow, fullWidth: true, isLoading: waiting == .copy) { hand(.copy) }
            }
            .disabled(waiting != nil || (address == nil && !desk.canWrite))
        }
    }

    /// Where people can open the game right now: in the Store, or behind its private link.
    private var address: String? { project.sharedID }

    /// A game that nobody else can open gets its private link first. That takes one tap, and no review.
    private func hand(_ way: Way) {
        Task {
            waiting = way
            defer { waiting = nil }
            if address == nil, let failure = await model.goLive(isQuiet: true) {
                Haptics.play(.failure)
                if failure != .conflict { app.toasts.error(tr(failure.key)) }
                return
            }
            guard let address = model.project?.sharedID else { return }
            switch way {
            case .copy:
                UIPasteboard.general.string = (GameID.isLink(address) ? GamePlayAddress.url(address)
                    : OnvoConfig.webBaseURL.appendingPathComponent("games").appendingPathComponent(address)).absoluteString
                Haptics.play(.success)
                app.toasts.success(tr("share.copied"))
            case .invite:
                do { app.router.present(.shareGame(try await app.api.games.card(address), room: nil)) } catch { app.toasts.failure(error) }
            }
        }
    }
}

/// The cover of the card grows into the page.
struct ProjectZoom: ViewModifier {
    let id: String
    @Environment(\.coverNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let namespace, !reduceMotion {
            content.navigationTransition(.zoom(sourceID: "project/" + id, in: namespace))
        } else {
            content
        }
    }
}
