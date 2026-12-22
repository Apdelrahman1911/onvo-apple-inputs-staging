import SwiftUI

/// Blocked-words manager — add (chip) / remove, persisted via setBlockedWords.
struct BlockedWordsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @State private var words: [String] = []
    @State private var draft = ""
    @State private var loading = true

    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 8)]

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField(tr("settings.safety.blockedWordsPlaceholder"), text: $draft)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit(add)
                    Button(tr("settings.safety.addWord"), action: add)
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: { Text(tr("settings.safety.blockedWordsDesc")) }
            if !words.isEmpty {
                Section {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                        ForEach(words, id: \.self) { word in
                            HStack(spacing: 4) {
                                Text(word).font(.subheadline)
                                Button { remove(word) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color(.secondarySystemBackground), in: Capsule())
                        }
                    }
                }
            }
        }
        .navigationTitle(tr("settings.safety.blockedWords"))
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if loading { ProgressView() } }
        .task { words = (try? await model.api.settings.blockedWords()) ?? []; loading = false }
    }

    private func add() {
        let w = draft.trimmingCharacters(in: .whitespaces).lowercased()
        guard !w.isEmpty, !words.contains(w) else { return }
        let previous = words
        words.append(w); draft = ""
        Task { await persist(revertingTo: previous) }
    }
    private func remove(_ word: String) {
        let previous = words
        words.removeAll { $0 == word }
        Task { await persist(revertingTo: previous) }
    }
    /// Persist the current word list; on failure roll back to `previous` and toast.
    private func persist(revertingTo previous: [String]) async {
        do { words = try await model.api.settings.setBlockedWords(words) }
        catch let e as APIError { words = previous; toasts.error(e.message) }
        catch { words = previous; toasts.error(tr("toast.networkError")) }
    }
}

/// Blocked accounts list — unblock per row.
struct BlockedAccountsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @State private var rows: [BlockedRow] = []
    @State private var loading = true

    var body: some View {
        List {
            ForEach(rows) { row in
                HStack(spacing: OnvoSpacing.md) {
                    Avatar(url: row.targetAvatarUrl, name: row.targetLabel, size: 40, isGuest: row.isGuest)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.targetLabel).font(.subheadline.weight(.semibold))
                        if let h = row.targetHandle { Text(h).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button(tr("profile.unblock")) { unblock(row) }
                        .font(.caption.weight(.semibold)).buttonStyle(.bordered)
                }
            }
        }
        .listStyle(.plain)
        .overlay { if rows.isEmpty, !loading { ContentUnavailableView(tr("settings.safety.noBlocked"), systemImage: "hand.raised") } }
        .navigationTitle(tr("settings.safety.blocked"))
        .navigationBarTitleDisplayMode(.inline)
        .task { rows = (try? await model.api.settings.blocked()) ?? []; loading = false }
    }

    private func unblock(_ row: BlockedRow) {
        guard let idx = rows.firstIndex(where: { $0.id == row.id }) else { return }
        let removed = rows.remove(at: idx)
        Task {
            do { try await model.api.settings.unblock(id: row.id) }
            catch let e as APIError { rows.insert(removed, at: min(idx, rows.count)); toasts.error(e.message) }
            catch { rows.insert(removed, at: min(idx, rows.count)); toasts.error(tr("toast.networkError")) }
        }
    }
}
