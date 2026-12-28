import SwiftUI

/// One chat in a list: the AI that works in it, or the art of its game with the sign of that AI, its title and what it is doing.
struct BuildSessionRow: View {
    let session: BuildSession
    let state: BuildSession.State
    let project: Project?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            picture
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: session.title).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1).autoDirection(session.title)
                Text(BuildStateText.line(of: session, state: state, project: project))
                    .onvoFont(.meta)
                    .foregroundStyle(color)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if state == .working {
                ProgressView().controlSize(.small).tint(OnvoColor.textSecondary)
            } else {
                Text(verbatim: time).onvoFont(.caption).monospacedDigit()
                    .foregroundStyle(OnvoColor.textTertiary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var time: String {
        session.updated.map { OnvoFormat.relative($0) } ?? ""
    }

    private var color: Color {
        switch state {
        case .waiting, .ready: OnvoColor.accent
        case .failed: OnvoColor.danger
        case .working, .idle: OnvoColor.textSecondary
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let project {
            CoverImage(project.images.first, title: StudioText.title(project), ratio: .square, radius: OnvoRadius.lg)
                .frame(width: 48, height: 48)
                .overlay(alignment: .bottomTrailing) {
                    if let mark {
                        AgentMark(mark: mark, size: 22).background(OnvoColor.canvas, in: RoundedRectangle.onvo(7))
                            .padding(2).background(OnvoColor.canvas, in: RoundedRectangle.onvo(9)).offset(x: 5, y: 5)
                    }
                }
        } else {
            AgentMark(mark: mark ?? .plug, size: 48)
        }
    }

    private var mark: AgentSummary.Mark? { session.agent.map { AgentSummary.Mark(label: $0) } }
}

extension View {
    /// Renaming and deleting a chat, from its page or from a list.
    func managesBuildSession(_ session: BuildSession?, desk: BuildDesk, isRenaming: Binding<Bool>, isDeleting: Binding<Bool>,
                             onDeleted: @escaping () -> Void = {}) -> some View {
        modifier(ManagesBuildSession(session: session, desk: desk, isRenaming: isRenaming, isDeleting: isDeleting, onDeleted: onDeleted))
    }
}

private struct ManagesBuildSession: ViewModifier {
    let session: BuildSession?
    let desk: BuildDesk
    @Binding var isRenaming: Bool
    @Binding var isDeleting: Bool
    let onDeleted: () -> Void
    @State private var title = ""
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content
            .onChange(of: isRenaming) { _, isOpen in if isOpen { title = session?.title ?? "" } }
            .alert(tr("build.chat.rename"), isPresented: $isRenaming) {
                TextField(tr("build.chat.name"), text: $title)
                Button(tr("build.chat.save")) { run { try await desk.rename($0, to: title) } }
                Button(tr("confirm.cancel"), role: .cancel) {}
            }
            .confirmationDialog(tr("build.chat.delete.title"), isPresented: $isDeleting, titleVisibility: .visible) {
                Button(tr("build.chat.delete"), role: .destructive) {
                    run {
                        try await desk.delete($0)
                        onDeleted()
                    }
                }
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: { Text(tr("build.chat.delete.body")) }
    }

    private func run(_ action: @escaping (String) async throws -> Void) {
        guard let id = session?.id else { return }
        Task { do { try await action(id) } catch { app.toasts.failure(error) } }
    }
}
