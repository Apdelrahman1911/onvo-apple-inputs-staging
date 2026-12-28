import Foundation
import Observation

/// A group while its name and people are chosen.
@MainActor @Observable
final class GroupEditorModel {
    var name = "" { didSet { if name != oldValue { wasRefused = false } } }
    private(set) var picked: [Author] = []
    private(set) var isSending = false
    /// Somebody can not be added. The server does not say who.
    private(set) var wasRefused = false
    let people: PeoplePickerModel

    @ObservationIgnored private let mode: GroupEditorSheet.Mode
    @ObservationIgnored private let inbox: InboxModel
    @ObservationIgnored private let room: GroupRoom

    init(mode: GroupEditorSheet.Mode, inbox: InboxModel, relationships: Relationships) {
        self.mode = mode
        self.inbox = inbox
        switch mode {
        case .create:
            room = .new
            people = PeoplePickerModel(inbox: inbox, relationships: relationships)
        case .add(let group, _):
            room = .adding(to: group.members.count)
            people = PeoplePickerModel(inbox: inbox, relationships: relationships, hidden: Set(group.members.map(\.id)))
        }
    }

    var isNew: Bool {
        if case .create = mode { return true }
        return false
    }

    var most: Int { room.most }
    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var isReady: Bool {
        room.fits(picked.count) && !isSending && (!isNew || (!title.isEmpty && title.fits(ChatGroup.maxNameLength)))
    }

    func isPicked(_ person: Author) -> Bool { picked.contains { $0.id == person.id } }
    func canToggle(_ person: Author) -> Bool { !isSending && (isPicked(person) || picked.count < room.most) }

    func toggle(_ person: Author) {
        guard canToggle(person) else { return }
        wasRefused = false
        if isPicked(person) {
            picked.removeAll { $0.id == person.id }
        } else {
            picked.append(person)
            // The next name can be typed at once.
            people.query = ""
        }
    }

    /// Sends once. A second try has to come from a person, because the server can not tell a
    /// repetition from a second group.
    /// - Returns: the group, or nil when the server refused one of the people.
    func send() async throws -> String? {
        guard isReady else { return nil }
        (isSending, wasRefused) = (true, false)
        defer { isSending = false }
        do {
            let ids = picked.map(\.id)
            switch mode {
            case .create:
                let id = try await inbox.api.groups.create(name: title, members: ids)
                Task { [inbox] in await inbox.groups.refresh() }
                return id
            case .add(let group, let onAdded):
                try await inbox.api.groups.addMembers(ids, to: group.id)
                onAdded()
                return group.id
            }
        } catch let error as APIError where error.httpStatus == 403 || error.httpStatus == 422 {
            wasRefused = true
            return nil
        }
    }
}
