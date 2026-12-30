// Raw mail.json facts only: does the file exist, and does it say remember=true? The app never opens the
// Keychain and never trusts a parsed value beyond those two facts — mailsettings.load() in the CLI is the
// authority on whether the settings are usable.

import Foundation

struct MailFacts: Equatable {
    var exists = false
    var remember = false
    var transport: String?

    static func load(fromPath path: String) -> MailFacts {
        guard FileManager.default.isReadableFile(atPath: path),
              let data = FileManager.default.contents(atPath: path),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return MailFacts(exists: FileManager.default.fileExists(atPath: path))
        }
        return MailFacts(exists: true, remember: dict["remember"] as? Bool ?? false,
                         transport: dict["transport"] as? String)
    }
}

/// The saved mailbox settings, decoded defensively for re-entering the
/// Mailbox form: the CLI's setup --mail shows the saved answers as
/// defaults, and the app restores the same values. Passwords are never
/// in mail.json (they live in the Keychain), so they are never
/// prefilled. A file that does not parse as the CLI's shape yields nil,
/// and the form falls back to domain suggestions.
struct SavedMailSettings: Equatable {
    var email = ""
    var provider = ""
    var smtpServer = "", smtpSecurity = "", smtpUser = ""
    var imapServer = "", imapSecurity = "", imapUser = ""
    var ca = ""
    var clientID = ""
    var tenant = ""
    var remember = false

    static func load(fromPath path: String) -> SavedMailSettings? {
        guard FileManager.default.isReadableFile(atPath: path),
              let data = FileManager.default.contents(atPath: path),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any],
              let email = dict["email"] as? String, !email.isEmpty,
              let transport = dict["transport"] as? String else { return nil }
        var saved = SavedMailSettings()
        saved.email = email
        saved.remember = dict["remember"] as? Bool ?? false
        switch transport {
        case "smtp":
            saved.provider = "smtp"
            guard let smtp = dict["SMTP"] as? [String: Any], let imap = dict["IMAP"] as? [String: Any] else { return nil }
            saved.smtpServer = smtp["server"] as? String ?? ""
            saved.smtpSecurity = smtp["security"] as? String ?? ""
            saved.smtpUser = smtp["user"] as? String ?? ""
            saved.imapServer = imap["server"] as? String ?? ""
            saved.imapSecurity = imap["security"] as? String ?? ""
            saved.imapUser = imap["user"] as? String ?? ""
            saved.ca = dict["ca"] as? String ?? ""
        case "graph", "gmail":
            saved.provider = transport
            guard let clientID = dict["client_id"] as? String, !clientID.isEmpty else { return nil }
            saved.clientID = clientID
            saved.tenant = dict["tenant"] as? String ?? "common"
        default:
            return nil
        }
        return saved
    }
}
