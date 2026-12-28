import Foundation

/// The one line below the name of a plan.
enum PlanLine: Equatable {
    case renews(Date)
    case until(Date)
    case changes(to: MembershipPlan, on: Date)
}

/// A payment that needs attention or is on its way.
enum PaymentIssue: Equatable {
    case appleGrace(until: Date?)
    case appleRetry
    case webDue
    /// An order on the web that may still go through.
    case webWaiting
}

/// Something about closing the account that has to be said first.
enum ClosingWarning: Equatable { case apple, web }

extension MembershipStatus {
    /// - Parameter renewal: what this device's Apple Account knows. Without it the app must not
    ///   claim that an Apple plan renews, because the server is not told when renewal is turned off.
    func line(renewal: PlanRenewal?) -> PlanLine? {
        guard tier != nil, let end = currentPeriodEnd else { return nil }
        guard state != "canceled" else { return .until(end) }
        switch provider {
        case "apple":
            guard let renewal, renewal.renews else { return .until(end) }
            if let next = renewal.next, next != plan { return .changes(to: next, on: end) }
            return .renews(end)
        case "stripe":
            return state == "active" ? .renews(end) : .until(end)
        default:
            return .until(end)
        }
    }

    func paymentIssue(renewal: PlanRenewal?) -> PaymentIssue? {
        // Somebody who pays on the web by now does not care about an old card at Apple.
        if tier == nil || provider == "apple" {
            switch renewal?.trouble {
            case .grace(let date): return .appleGrace(until: date ?? currentPeriodEnd)
            case .retry: return .appleRetry
            case nil: break
            }
        }
        guard let checkout else { return nil }
        if checkout.needsPayment { return .webDue }
        return checkout.blocksPurchase ? .webWaiting : nil
    }

    /// Closing an account never cancels a subscription.
    func closingWarning(renewal: PlanRenewal?) -> ClosingWarning? {
        guard tier != nil else { return nil }
        switch provider {
        case "apple": return renewal?.renews == false ? nil : .apple
        case "stripe": return state == "active" ? .web : nil
        default: return nil
        }
    }
}

/// Why the server refused a photo or a file. It only sends a sentence, so this goes by its beginning.
enum UploadLimit: Equatable, Sendable {
    case storage, month

    init?(_ error: any Error) {
        guard let error = error as? APIError, error.httpStatus == 403 else { return nil }
        let message = error.message.lowercased()
        if message.hasPrefix("monthly upload quota") {
            self = .month
        } else if message.hasPrefix("storage quota") || message.hasPrefix("upload quota") {
            self = .storage
        } else {
            return nil
        }
    }
}
