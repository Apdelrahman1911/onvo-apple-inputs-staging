import Foundation
import ObjectiveC

extension AppModel {
    /// The inbox of the current login. It lives exactly as long as its `MemberSession`, so
    /// nothing of one account can show up in another.
    var inbox: InboxModel {
        if let known = objc_getAssociatedObject(session, &InboxKey.address) as? InboxModel { return known }
        let new = InboxModel(api: api) { [weak self] in self?.status?.user.id }
        objc_setAssociatedObject(session, &InboxKey.address, new, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return new
    }

    /// Plus and Creator see hints about senders, receipts, and can take questions back.
    var seesHints: Bool { status?.user.plusActive ?? false }
}

private enum InboxKey {
    /// Only its address is used.
    @MainActor static var address: UInt8 = 0
}
