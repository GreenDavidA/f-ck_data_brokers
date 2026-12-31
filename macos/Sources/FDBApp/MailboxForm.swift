// The mailbox wizard's decisions, out of the view: which pages a provider
// gets, what Next refuses on each, how the picked address resolves, and
// how one side's server/security/user fill from an address. Pure
// Foundation — both the sidebar screen and the walkthrough render over
// these, so the two fill rules cannot drift apart.

import Foundation

enum MailboxPages {
    struct Page {
        let title: String
        let ids: [String]
    }

    /// SMTP and IMAP on different pages, as the CLI asks for them in
    /// separate blocks. OAuth providers ask for a client ID instead,
    /// tenant only for Microsoft, so they fit on one page; clear asks
    /// for nothing else.
    static func pages(provider: String) -> [Page] {
        let addressPage = Page(title: "Email address",
                              ids: ["mailbox_address", "mailbox_other_email", "provider"])
        switch provider {
        case "graph":
            return [addressPage, Page(title: "Sign-in", ids: ["oauth_id", "tenant", "remember"])]
        case "gmail":
            return [addressPage, Page(title: "Sign-in", ids: ["oauth_id", "remember"])]
        case "clear":
            return [Page(title: "Mailbox", ids: ["provider"])]
        default:
            return [addressPage,
                    Page(title: "Sending (SMTP)",
                         ids: ["smtp_user", "smtp_server", "smtp_security", "smtp_password", "save_smtp"]),
                    Page(title: "Reading (IMAP)",
                         ids: ["imap_user", "imap_server", "imap_security", "imap_password", "save_imap", "ca"])]
        }
    }

    /// This page's own requirement before Next: the address on the first
    /// page, the server field on the sending and reading pages.
    /// Validated on tap, as a refusal notice, not as a live label. The
    /// last page is validated on save.
    static func problem(page: Int, text: [String: String]) -> String? {
        guard (text["provider"] ?? "smtp") != "clear" else { return nil }
        switch page {
        case 0:
            if MailServers.isOther(text["mailbox_address"] ?? "")
                && !Plausible.email(text["mailbox_other_email"] ?? "") {
                return "Give the email address for Other."
            }
            return nil
        case 1:
            return ["smtp", "bridge"].contains(text["provider"] ?? "smtp")
                && (text["smtp_server"] ?? "").isEmpty ? "Give the SMTP server." : nil
        case 2:
            return ["smtp", "bridge"].contains(text["provider"] ?? "smtp")
                && (text["imap_server"] ?? "").isEmpty ? "Give the IMAP server." : nil
        default:
            return nil
        }
    }

    /// The mailbox address currently resolved: the picked address, or
    /// the typed one when Other is picked.
    static func resolvedAddress(mailboxAddress: String, otherEmail: String) -> String {
        if MailServers.isOther(mailboxAddress) {
            return otherEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return mailboxAddress
    }

    /// One side's fill from an address, as the CLI's configure does. The
    /// user always follows the address; server/security follow only
    /// when forced (seed, provider change) or the current server is
    /// still the last suggestion — a hand-edited server stays as-is.
    /// nil when the provider has no side fill or no suggestion applies.
    static func fill(side: String, provider: String, email: String,
                     currentServer: String, currentSecurity: String, currentUser: String,
                     lastSuggested: String, force: Bool)
        -> (server: String, security: String, user: String, lastSuggested: String)? {
        guard ["smtp", "bridge"].contains(provider), !email.isEmpty,
              let suggestion = MailServers.suggestion(for: email, provider: provider) else { return nil }
        let suggestedServer = side == "smtp" ? suggestion.smtpServer : suggestion.imapServer
        let suggestedSecurity = side == "smtp" ? suggestion.smtpSecurity : suggestion.imapSecurity
        if force || currentServer.isEmpty || currentServer == lastSuggested {
            return (suggestedServer, suggestedSecurity, email, suggestedServer)
        }
        return (currentServer, currentSecurity, email, lastSuggested)
    }
}
