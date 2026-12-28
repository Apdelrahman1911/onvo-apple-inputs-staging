import Foundation
import Observation

/// The people and groups of a share sheet, and what was sent to each of them.
@MainActor @Observable
final class RecipientsModel {
    enum Progress: Equatable { case sending, sent, failed(Delivery.Refusal) }

    /// What to send. The same for everybody, and it can change between two taps.
    struct Parcel: Equatable {
        var text: String
        var game: GameRef?
        /// The same as words and an address, for a server that does not take the card.
        var plain: String?
    }

    private(set) var suggested: LoadState<[Recipient]> = .idle
    /// What the field asks for, and what was found for it. Nil while nobody searches.
    private(set) var found: LoadState<[Recipient]>?
    private(set) var isSearching = false
    private(set) var progress: [ChatID: Progress] = [:]

    @ObservationIgnored private var api: OnvoAPI?
    @ObservationIgnored private var me: String?
    @ObservationIgnored private var groups: [GroupChat] = []
    /// The last attempt for each chat. A retry of the same thing has to carry the same ID.
    @ObservationIgnored private var attempts: [ChatID: OutboxMessage] = [:]
    @ObservationIgnored private let debounce: Debouncer
    @ObservationIgnored private var query: String?
    @ObservationIgnored private let sleep: Sleep

    init(sleep: @escaping Sleep = Pause.real) {
        self.sleep = sleep
        debounce = Debouncer(delay: .milliseconds(180), sleep: sleep)
    }

    // MARK: Who

    func load(_ api: OnvoAPI, me: String?) async {
        self.api = api
        self.me = me
        guard suggested.value == nil else { return }
        suggested.begin()
        async let groups = result { try await api.groups.list(limit: 50).items }
        async let chats = result { try await api.direct.list(limit: 50).items }
        async let people = result { try await api.users.suggested(limit: 8) }
        let (g, c, p) = await (groups, chats, people)
        self.groups = (try? g.get()) ?? []
        let list = Recipient.suggested(groups: self.groups, chats: (try? c.get()) ?? [], people: (try? p.get()) ?? [], me: me)
        // One list that failed is no reason to hide the others.
        if list.isEmpty, case .failure(let error) = c {
            suggested.finish(.failure(error))
        } else {
            suggested.finish(.success(list))
        }
    }

    func search(_ text: String) {
        guard let next = Recipient.query(text) else {
            debounce.cancel()
            (query, found, isSearching) = (nil, nil, false)
            return
        }
        guard next != query || found?.error != nil else { return }
        query = next
        isSearching = true
        // Groups are known already, so they do not wait for the server.
        let known = Recipient.matches(next, groups: groups, people: [], me: me)
        if known.isEmpty { if found?.value == nil { found = .loading } } else { found = .loaded(known) }
        debounce { [weak self] in await self?.find(next) }
    }

    private func find(_ text: String) async {
        guard let api else { return }
        // The API searches from two letters on.
        let people = text.count < 2 ? .success([]) : await result { try await api.users.search(text) }
        guard query == text, !Task.isCancelled else { return }
        isSearching = false
        let known = Recipient.matches(text, groups: groups, people: (try? people.get()) ?? [], me: me)
        if known.isEmpty, case .failure(let error) = people {
            found = APIError.shown(error).map(LoadState.failed) ?? .idle
        } else {
            found = .loaded(known)
        }
    }

    // MARK: Sending

    /// - Returns: why it did not arrive, or nil when it did or is already on its way.
    func send(_ parcel: Parcel, to recipient: Recipient) async -> Delivery.Refusal? {
        guard let api, progress[recipient.id] != .sending, progress[recipient.id] != .sent else { return nil }
        progress[recipient.id] = .sending
        var refusal = await deliver(parcel.text, parcel.game, to: recipient, api)
        // The server answered, but could not make the card. The friend still gets the way in.
        if let refused = refusal, refused.reason == .other, refused.status != 0, parcel.game != nil, let plain = parcel.plain,
           !Task.isCancelled {
            refusal = await deliver(plain, nil, to: recipient, api)
        }
        progress[recipient.id] = Task.isCancelled && refusal != nil ? nil : refusal.map(Progress.failed) ?? .sent
        return refusal
    }

    private func deliver(_ text: String, _ game: GameRef?, to recipient: Recipient, _ api: OnvoAPI) async -> Delivery.Refusal? {
        let new = OutboxMessage(to: recipient.id, body: text, game: game)
        let last = attempts[recipient.id]
        // The server refuses an old ID with a new content.
        let message = last?.body == new.body && last?.game == new.game ? last ?? new : new
        attempts[recipient.id] = message
        // The card has less time, because there is another way after it.
        return await Delivery(api: api, limit: .seconds(game == nil ? 12 : 7), sleep: sleep).send(message)
    }

    private nonisolated func result<Value: Sendable>(_ load: @Sendable () async throws -> Value) async -> Result<Value, any Error> {
        do { return .success(try await load()) } catch { return .failure(error) }
    }
}
