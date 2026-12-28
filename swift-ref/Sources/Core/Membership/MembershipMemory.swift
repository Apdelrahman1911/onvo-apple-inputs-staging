import Foundation

/// The little that has to survive a restart, for one member.
struct MembershipMemory {
    private let defaults: UserDefaults
    private let prefix: String

    init(member: String, defaults: UserDefaults) {
        self.defaults = defaults
        prefix = "onvo.membership.\(member)."
    }

    /// Transactions the server already granted. Without them every start would send them again.
    var accepted: Set<UInt64> {
        get { Set((defaults.stringArray(forKey: prefix + "accepted") ?? []).compactMap(UInt64.init)) }
        // Ids grow with time, so the largest are the newest.
        nonmutating set { defaults.set(newValue.sorted().suffix(40).map(String.init), forKey: prefix + "accepted") }
    }

    /// A purchase that waits for somebody's approval. A refusal is never announced, so it is
    /// forgotten after a day.
    func approval(at now: Date) -> MembershipPlan? {
        guard let plan = defaults.string(forKey: prefix + "approval"),
              let asked = defaults.object(forKey: prefix + "approval.date") as? Date,
              now.timeIntervalSince(asked) < 86_400 else { return nil }
        return MembershipPlan(rawValue: plan)
    }

    func setApproval(_ plan: MembershipPlan?, at now: Date) {
        defaults.set(plan?.rawValue, forKey: prefix + "approval")
        defaults.set(plan == nil ? nil : now, forKey: prefix + "approval.date")
    }
}
