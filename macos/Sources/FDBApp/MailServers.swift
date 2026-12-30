// Server suggestions from the profile email's domain, mirroring the
// CLI's own defaults: mailsettings.FREE_MAIL for the SMTP host (the
// IMAP host derived by reading_server, smtp -> imap on the first
// label), and Bridge's local servers for bridge. Ports and security
// follow mailsettings.endpoint's defaults: SMTP starttls on 587,
// IMAP ssl on 993, Bridge starttls on its local ports. Unknown
// domains suggest nothing — the fields stay blank and required.
// tests/test_macos_mailservers.py pins the hosts to FREE_MAIL.

import Foundation

enum MailServers {
    /// The address-picker value for "an address not in your details":
    /// never a real address (those contain "@"), so it cannot collide.
    static let otherSentinel = "__other__"

    /// The picker options for a side: every entered address, then Other.
    static func addressOptions(emails: [String]) -> [String] {
        emails + [otherSentinel]
    }

    static func isOther(_ value: String) -> Bool { value == otherSentinel }

    /// The provider a domain belongs to, for pre-selecting the Provider
    /// dropdown when an address is picked. A suggestion only: the CLI
    /// never gates --mail by domain, and the dropdown stays editable
    /// (a Gmail address can still go out by plain SMTP).
    static func identifiedProvider(for email: String) -> String {
        switch email.split(separator: "@").last.map { String($0).lowercased() } ?? "" {
        case "gmail.com", "googlemail.com": return "gmail"
        case "outlook.com", "hotmail.com", "live.com": return "graph"
        case "proton.me", "protonmail.com": return "bridge"
        default: return "smtp"
        }
    }

    struct Suggestion {
        let smtpServer: String
        let smtpSecurity: String
        let imapServer: String
        let imapSecurity: String
    }

    static func suggestion(for email: String, provider: String) -> Suggestion? {
        if provider == "bridge" {
            return Suggestion(smtpServer: "127.0.0.1:1025", smtpSecurity: "starttls",
                              imapServer: "127.0.0.1:1143", imapSecurity: "starttls")
        }
        guard provider == "smtp" else { return nil }
        let domain = email.split(separator: "@").last.map { String($0).lowercased() } ?? ""
        switch domain {
        case "gmail.com", "googlemail.com":
            return Suggestion(smtpServer: "smtp.gmail.com:587", smtpSecurity: "starttls",
                              imapServer: "imap.gmail.com:993", imapSecurity: "ssl")
        case "outlook.com", "hotmail.com", "live.com":
            return Suggestion(smtpServer: "smtp-mail.outlook.com:587", smtpSecurity: "starttls",
                              imapServer: "imap-mail.outlook.com:993", imapSecurity: "ssl")
        case "yahoo.com":
            return Suggestion(smtpServer: "smtp.mail.yahoo.com:587", smtpSecurity: "starttls",
                              imapServer: "imap.mail.yahoo.com:993", imapSecurity: "ssl")
        case "icloud.com", "me.com":
            return Suggestion(smtpServer: "smtp.mail.me.com:587", smtpSecurity: "starttls",
                              imapServer: "imap.mail.me.com:993", imapSecurity: "ssl")
        default:
            return nil
        }
    }
}
