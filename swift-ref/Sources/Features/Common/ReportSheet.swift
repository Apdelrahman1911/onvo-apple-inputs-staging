import SwiftUI

/// What a report is about. Games, their replies and their rooms go to an address of their own.
enum ReportSubject: Hashable {
    case account(ReportsAPI.Target, id: String)
    case game(id: String)
    case gameReply(id: String, game: String)
    case room(id: String, game: String)

    init(_ target: ReportTarget) {
        switch target.kind {
        case .message: self = .account(.message, id: target.id)
        case .user: self = .account(.user, id: target.id)
        case .story: self = .account(.story, id: target.id)
        case .post: self = .account(.post, id: target.id)
        case .game: self = .game(id: target.id)
        }
    }

    /// A report about a person can close their account, so it is asked for twice.
    var isPerson: Bool {
        if case .account(.user, _) = self { true } else { false }
    }

    @MainActor var title: String {
        switch self {
        case .account(.post, _): tr("postMenu.report")
        case .account: tr("report.title")
        case .game: tr("games.report.game")
        case .gameReply: tr("games.report.reply")
        case .room: tr("games.report.room")
        }
    }
}

enum ReportReason: String, CaseIterable, Identifiable {
    case spam, harassment, hate, nudity, violence, other
    var id: String { rawValue }

    @MainActor var title: String { tr("report.reason.\(rawValue)") }

    /// Reports of games are one text for the moderators, who read English.
    var forModerators: String {
        switch self {
        case .spam: "Spam or scam"
        case .harassment: "Harassment or bullying"
        case .hate: "Hate speech or symbols"
        case .nudity: "Nudity or sexual content"
        case .violence: "Violence or threats"
        case .other: "Something else"
        }
    }
}

/// Reports a post, a reply, a story, a person, a game or a room.
struct ReportSheet: View {
    private let subject: ReportSubject
    private let onGone: (() -> Void)?
    /// Chosen by the person. A reason that is already there would be sent by accident.
    @State private var reason: ReportReason?
    @State private var note = ""
    @State private var isSending = false
    @State private var asksAgain = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private static let longestNote = 1000

    /// - Parameter onGone: what is reported was deleted meanwhile. Whoever lists it takes it away
    ///   and says so. Without it the sheet says so itself.
    init(_ subject: ReportSubject, onGone: (() -> Void)? = nil) {
        self.subject = subject
        self.onGone = onGone
    }

    init(target: ReportTarget) { self.init(ReportSubject(target)) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(subject.title)
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                    Text(tr("report.subtitle"))
                        .onvoFont(.callout)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    GroupedSection(tr("report.reason.label"), isRaised: true) {
                        ForEach(ReportReason.allCases) { option in
                            ActionRow(option.title, accessory: option == reason ? .check : .none) { reason = option }
                        }
                    }
                    TextField(tr("report.notePlaceholder"), text: $note,
                              prompt: Text(tr("report.notePlaceholder")).foregroundStyle(OnvoColor.textTertiary), axis: .vertical)
                        .onvoFont(.callout)
                        .foregroundStyle(OnvoColor.text)
                        .tint(OnvoColor.ring)
                        .lineLimit(3...8)
                        .padding(OnvoSpacing.lg)
                        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
                        .onChange(of: note) { _, text in
                            if !text.fits(Self.longestNote) { note = text.trimmed(to: Self.longestNote) }
                        }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.sm)
                .disabled(isSending)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .readableWidth()
        .bottomActionBar {
            OnvoButton(tr(isSending ? "report.submitting" : "report.submit"), size: .large, fullWidth: true, isLoading: isSending) {
                if subject.isPerson { asksAgain = true } else { send() }
            }
            .disabled(reason == nil)
        }
        .confirmationDialog(tr("report.person.title"), isPresented: $asksAgain, titleVisibility: .visible) {
            Button(tr("report.submit"), role: .destructive, action: send)
            Button(tr("confirm.cancel"), role: .cancel) {}
        } message: { Text(tr("report.person.text")) }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isSending)
        .sensoryFeedback(.selection, trigger: reason)
    }

    private func send() {
        guard !isSending, let reason else { return }
        isSending = true
        Task { [model, dismiss] in
            defer { isSending = false }
            do {
                try await submit(reason)
                Haptics.play(.success)
                model.toasts.success(tr("report.success"))
                dismiss()
            } catch {
                switch FailureText(error, isOnline: NetworkStatus.shared.isOnline).kind {
                case .notFound:
                    if let onGone { onGone() } else { model.toasts.info(tr("report.gone")) }
                    dismiss()
                case .other, .forbidden: model.toasts.error(tr("report.error"))
                default: model.toasts.failure(error)
                }
            }
        }
    }

    private func submit(_ reason: ReportReason) async throws {
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        // The API shortens this to what it takes.
        let words = note.isEmpty ? reason.forModerators : reason.forModerators + ": " + note
        switch subject {
        case .account(let type, let id):
            try await model.api.reports.submit(targetType: type, targetId: id, reason: reason.rawValue, note: note.isEmpty ? nil : note)
        case .game(let id): try await model.api.games.report(.game, game: id, reason: words)
        case .gameReply(let id, let game): try await model.api.games.report(.comment(id), game: game, reason: words)
        case .room(let id, let game): try await model.api.games.report(.room(id), game: game, reason: words)
        }
    }
}

#if DEBUG
#Preview("Report") {
    ReportSheet(target: ReportTarget(kind: .post, id: "1")).environment(AppModel())
}
#endif
