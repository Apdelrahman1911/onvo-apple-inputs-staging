import UIKit

/// A mail to the people who can help with an account.
@MainActor
enum SupportMail {
    private static let address = "support@onvo.me"

    /// For somebody who does not know how they signed in. The mail asks for what helps to find the account.
    static func findAccount() { write(subject: tr("auth.help.mail.subject"), text: tr("auth.help.mail.text")) }

    /// Without a mail app the address is copied, so it can still be used somewhere else.
    static func write() { write(subject: nil, text: nil) }

    private static func write(subject: String?, text: String?) {
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = address
        if let subject, let text { mail.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: text)] }
        guard let url = mail.url else { return }
        UIApplication.shared.open(url) { isOpen in
            guard !isOpen else { return }
            UIPasteboard.general.string = address
            ToastCenter.shared.info(tr("auth.menu.supportCopied", ["address": address]))
        }
    }
}
