import SwiftUI

/// The plain facts, each only when there is something to say.
struct GameInfoCard: View {
    let game: Game

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("games.info.title"))
            GroupedSection {
                if let languages = GamePageText.languages(game) {
                    row(tr("games.info.languages"), languages, .language)
                }
                row(tr("games.info.players"), GamePageText.players(game), .people)
                if game.allowsGuests, !game.isLink {
                    OnvoRow(tr("games.page.guests.rooms"), icon: .personCheck) { EmptyView() }
                }
                row(tr("games.info.orientation"), GamePageText.orientation(game), .rotatePhone)
                if let date = game.publishedAt {
                    row(tr("games.info.updated"), OnvoFormat.date(date), .calendar)
                }
                row(tr("games.info.version"), "\(game.version)", .layers)
                GameDownloadRow(game: game)
            }
        }
    }

    private func row(_ title: String, _ value: String, _ icon: OnvoIcon) -> some View {
        OnvoRow(title, icon: icon, value: value).accessibilityElement(children: .combine)
    }
}

/// The space the game takes on this device, and the way to free it. Only there when it is stored.
private struct GameDownloadRow: View {
    let game: Game
    @Environment(PlayCenter.self) private var play
    @State private var size: Int?
    @State private var asksToRemove = false

    /// Everything after which the size may be another one.
    private struct Moment: Equatable {
        let digest: String
        let stage: PlayCenter.Stage
        let downloads: Int
    }

    var body: some View {
        // The stack keeps the task and the question while the row comes and goes.
        VStack(spacing: 0) {
            if let size {
                let value = OnvoFormat.bytes(size)
                if play.session?.game.id == game.id {
                    OnvoRow(tr("games.info.download"), icon: .download, value: value).accessibilityElement(children: .combine)
                } else {
                    Button { asksToRemove = true } label: {
                        OnvoRow(tr("games.info.download"), icon: .download, value: value) {
                            Icon(.trash, size: 18).foregroundStyle(OnvoColor.textTertiary).accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.row)
                    .accessibilityHint(tr("games.info.download.remove"))
                }
            } else {
                Color.clear.frame(height: 0).accessibilityHidden(true)
            }
        }
        .task(id: Moment(digest: game.sha256, stage: play.stage, downloads: play.finishedDownloads)) {
            size = await play.downloadSize(of: game)
        }
        .confirmationDialog(tr("games.info.download"), isPresented: $asksToRemove, titleVisibility: .visible) {
            Button(tr("games.info.download.remove"), role: .destructive, action: remove)
            Button(tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(tr("games.info.download.note"))
        }
    }

    private func remove() {
        Task {
            let isGone = await play.removeDownload(of: game)
            Haptics.play(isGone ? .success : .failure)
            let left = await play.downloadSize(of: game)
            withOnvoAnimation(OnvoMotion.control) { size = left }
        }
    }
}
