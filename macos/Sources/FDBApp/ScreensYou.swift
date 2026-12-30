// Who you are and how the tool reaches you: the profile, the mailbox, and the standing decisions
// (work contacts, registries). Each screen pipes the exact answers the tool's prompts ask for,
// in the tool's own order — the same sequence a person types at a terminal.

import Foundation

enum YouScreens {

    static let profile = Screen(
        id: "setup-profile", title: "Your details",
        blurb: "The setup interview, as fields: what the brokers receive in every letter. Saved on this computer only. "
            + "A dash (-) in an optional field clears a saved value; blank keeps it.",
        fields: [
            Field(id: "name", label: "Full legal name", kind: .text,
                  help: "Your full legal name, as you use it — the CLI asks for nothing more structured than that.", required: true),
            Field(id: "email", label: "Email address (brokers reply here)", kind: .text),
            Field(id: "email2", label: "Other emails brokers may have", kind: .text, placeholder: "comma separated",
                  help: "Leave blank to keep what is saved; use Clear to remove a saved value."),
            Field(id: "reply_only", label: "First address is new, for these requests only", kind: .toggle,
                  help: "Only asked when you list another email. With it on, letters give brokers only the other one, and ask them not to add the new address."),
            Field(id: "alias_domain", label: "Your own catch-all domain", kind: .text, placeholder: "optional",
                  help: "A domain you own that delivers any address at it to your mailbox. Each broker gets its own address there, e.g. spokeo@optout.example.com, so mail sold on names the broker; letters still find you by the addresses above. Leave blank to keep what is saved; use Clear to remove a saved value."),
            Field(id: "country", label: "Country or territory", kind: .choice(["Australia", "Canada", "China", "European Union", "Hong Kong", "Japan", "Macao", "Taiwan", "United Kingdom", "United States", "Other"]),
                  help: "Pick one; the region field's list follows it. Hong Kong, Macao and Taiwan are separate: the CLI rejects 'China' as their country. European Union covers EEA-wide requests; pick a specific country when you have one.", required: true),
            Field(id: "region", label: "Region", kind: .text,
                  help: "A pick list where one exists; free text elsewhere."),
            Field(id: "city", label: "Town, city or locality", kind: .text,
                  help: "Free text, as you use it; letters carry it and no format is checked."),
            Field(id: "place", label: "Location for your request", kind: .choice(Places.options),
                  help: "Where you live most of the year. It picks which law your letters quote, how long brokers have to answer, and where complaints go. Blank keeps what is saved. Not sure? Anywhere else gives a general privacy-policy request.",
                  choiceLabels: Places.names),
        ],
        build: { v, _ in
            var answers = [v.v("name"), v.v("email"), v.v("email2")]
            if !v.v("email2").isEmpty { answers.append(v.on("reply_only") ? "y" : "n") }  // the tool only asks this with a second address
            // The tool's prompt order, country, city, region — the fields are
            // shown country, region, city, so the answers are gathered back.
            answers += [v.v("alias_domain"), v.v("country"), v.v("city"), v.v("region"), v.v("place")]
            return Run(argv: ["setup"], stdin: Run.lines(answers))
        },
        check: { v in
            if v.v("name").isEmpty { return "The tool needs a name for the letters." }
            if !Plausible.email(v.v("email")) { return "That does not look like an email address." }
            if v.v("country").isEmpty { return "Pick a country or territory." }
            return nil
        })

    static let mailbox = Screen(
        id: "setup-mail", title: "Mailbox",
        blurb: "Configure the mailbox letters leave from and replies are read from. For iCloud: create an app-specific "
            + "password at appleid.apple.com (Sign-In and Security), then enter smtp.mail.me.com:587 and imap.mail.me.com:993 "
            + "with that password. Tick “Save SMTP password” or “Save IMAP password” to keep them in the system password "
            + "manager — which is what scheduled runs use. The tool saves both together when either is ticked, and asks "
            + "for the SMTP password first.",
        fields: [
            Field(id: "provider", label: "Provider", kind: .choice(["smtp", "bridge", "graph", "gmail", "clear"]),
                  help: "Graph is for Microsoft accounts, Gmail for Google accounts, Bridge for Proton Mail. The tool does not check the provider against your email's domain — pick the one your mailbox actually uses.", def: "smtp"),
            Field(id: "smtp_address", label: "Sending email address", kind: .text,
                  help: "The address letters leave from. Pick one of your addresses, or Other to type one not in your details."),
            Field(id: "smtp_other_email", label: "Email address", kind: .text, placeholder: "e.g. avery@example.com",
                  help: "When you leave the field, the server is suggested from its domain.", required: true),
            Field(id: "smtp_user", label: "SMTP username", kind: .text, help: "Filled from the address above; edit if your provider uses a different username."),
            Field(id: "smtp_server", label: "SMTP server (host:port)", kind: .text, placeholder: "smtp.mail.me.com:587",
                  help: "The sending server, with a port — e.g. smtp.mail.me.com:587.", required: true),
            Field(id: "smtp_security", label: "SMTP security", kind: .choice(["", "starttls", "ssl"]), def: "starttls"),
            Field(id: "save_smtp", label: "Save SMTP password in the system password manager", kind: .toggle),
            Field(id: "smtp_password", label: "SMTP app password", kind: .secret),
            Field(id: "imap_address", label: "Reading email address", kind: .text,
                  help: "The address replies are read from. Pick one of your addresses, or Other to type one not in your details."),
            Field(id: "imap_other_email", label: "Email address", kind: .text, placeholder: "e.g. avery@example.com",
                  help: "When you leave the field, the server is suggested from its domain.", required: true),
            Field(id: "imap_user", label: "IMAP username", kind: .text, help: "Filled from the address above; edit if your provider uses a different username."),
            Field(id: "imap_server", label: "IMAP server (host:port)", kind: .text, placeholder: "imap.mail.me.com:993",
                  help: "The reading server, with a port — e.g. imap.mail.me.com:993.", required: true),
            Field(id: "imap_security", label: "IMAP security", kind: .choice(["", "starttls", "ssl"]), def: "ssl"),
            Field(id: "save_imap", label: "Save IMAP password in the system password manager", kind: .toggle),
            Field(id: "imap_password", label: "IMAP password", kind: .secret, help: "Blank uses the SMTP password."),
            Field(id: "ca", label: "Trusted TLS certificate file (PEM)", kind: .text, help: "Blank is system trust."),
            Field(id: "oauth_id", label: "OAuth application client ID", kind: .text,
                  help: "For graph/gmail: from your own app registration. Sign-in then finishes in a browser window."),
            Field(id: "tenant", label: "Microsoft tenant ID or domain", kind: .text, help: "For graph only.", def: "common"),
            Field(id: "remember", label: "Save passwords in the system password manager", kind: .toggle),
        ],
        build: { v, _ in
            let provider = v.v("provider")
            guard provider != "clear" else { return Run(argv: ["setup", "--mail", "clear"]) }
            // The CLI has one --remember flag: it asks for both passwords
            // (SMTP first, IMAP blank = same) when either page's checkbox
            // is ticked. OAuth providers sign in in a browser instead.
            let remember = ["graph", "gmail"].contains(provider) ? v.on("remember")
                : v.on("save_smtp") || v.on("save_imap")
            var answers: [String]
            if ["graph", "gmail"].contains(provider) {
                answers = [v.v("oauth_id")]
                if provider == "graph" { answers.append(v.v("tenant")) }
            } else {
                answers = [v.v("smtp_server"), v.v("smtp_security"), v.v("smtp_user"),
                           v.v("imap_server"), v.v("imap_security"), v.v("imap_user"), v.v("ca")]
                if remember { answers += [v.v("smtp_password"), v.v("imap_password")] }
            }
            var argv = ["setup", "--mail", provider]
            if remember { argv.append("--remember") }
            return Run(argv: argv, stdin: Run.lines(answers))
        },
        check: { v in
            if v.v("provider") == "clear" { return nil }
            if ["graph", "gmail"].contains(v.v("provider")) && v.v("oauth_id").isEmpty {
                return "The OAuth providers need your application's client ID."
            }
            // The servers are required, not defaulted: a blank one used to
            // fall back to a guessed default, and only failed for providers
            // the tool does not know. Saying so up front is clearer.
            if ["smtp", "bridge"].contains(v.v("provider")) {
                if MailServers.isOther(v.v("smtp_address")) && !Plausible.email(v.v("smtp_other_email")) {
                    return "Give the email address for the Other sending address."
                }
                if MailServers.isOther(v.v("imap_address")) && !Plausible.email(v.v("imap_other_email")) {
                    return "Give the email address for the Other reading address."
                }
                if v.v("smtp_server").isEmpty { return "Give the SMTP server." }
                if v.v("imap_server").isEmpty { return "Give the IMAP server." }
            }
            // smtp and bridge both ask for passwords under --remember, SMTP
            // first — so saving either one needs the SMTP password entered.
            if ["smtp", "bridge"].contains(v.v("provider"))
                && (v.on("save_smtp") || v.on("save_imap")) && v.v("smtp_password").isEmpty {
                return v.on("save_imap") && !v.on("save_smtp")
                    ? "Saving an IMAP password also needs the SMTP password — the tool asks for it first. Tick “Save SMTP password” on the sending page."
                    : "Saving passwords needs the SMTP password."
            }
            return nil
        },
        requiresProfile: true)  // D11: the CLI asks for mail settings only once a profile exists (clear excepted)

    /// Which mailbox fields the current answers ask for: the CLI prompts
    /// only for the chosen provider's questions (servers for smtp/bridge,
    /// a client ID for the OAuth providers, a tenant only for graph).
    /// The password boxes always show on the server pages — the Save
    /// checkbox decides whether a password is saved, not whether the
    /// box exists. Both the Mailbox screen and the walkthrough's inline
    /// step render through this, so the two never drift.
    static func visibleFields(_ fields: [Field], provider: String, toggles: [String: Bool],
                              text: [String: String] = [:]) -> [Field] {
        fields.filter { field in
            switch field.id {
            case "provider": return true
            case "remember": return ["graph", "gmail"].contains(provider)
            case "save_smtp", "save_imap": return ["smtp", "bridge"].contains(provider)
            case "smtp_password", "imap_password": return ["smtp", "bridge"].contains(provider)
            case "smtp_address", "imap_address": return ["smtp", "bridge"].contains(provider)
            case "smtp_other_email": return ["smtp", "bridge"].contains(provider)
                && MailServers.isOther(text["smtp_address"] ?? "")
            case "imap_other_email": return ["smtp", "bridge"].contains(provider)
                && MailServers.isOther(text["imap_address"] ?? "")
            case "smtp_server", "smtp_security", "smtp_user",
                 "imap_server", "imap_security", "imap_user", "ca":
                return ["smtp", "bridge"].contains(provider)
            case "oauth_id": return ["graph", "gmail"].contains(provider)
            case "tenant": return provider == "graph"
            default: return true
            }
        }
    }

    static let simplelogin = Screen(
        id: "setup-simplelogin", title: "SimpleLogin aliases",
        blurb: "Send through a SimpleLogin alias per broker (paid service), a specific alias ID, or switch it off.",
        fields: [
            Field(id: "mode", label: "Mode", kind: .choice(["auto", "off", "ID"]), def: "auto"),
            Field(id: "alias_id", label: "Alias ID", kind: .text, help: "Only for mode ID."),
        ],
        build: { v, _ in
            let mode = v.v("mode")
            return Run(argv: ["setup", "--simplelogin", mode == "ID" ? v.v("alias_id") : mode])
        },
        check: { v in v.v("mode") == "ID" && v.v("alias_id").isEmpty ? "Give the alias ID." : nil })

    static let language = Screen(
        id: "setup-language", title: "Letter language",
        blurb: "Write first letters to German-speaking brokers (EU and Austria) in German, or everything in English again.",
        fields: [Field(id: "language", label: "Language", kind: .choice(["en", "de"]), def: "en")],
        build: { v, _ in Run(argv: ["setup", "--language", v.v("language")]) })

    static let business = Screen(
        id: "business", title: "Work contacts",
        blurb: "Companies that sell work contacts: off unless you turn it on. Blank shows the current setting.",
        fields: [Field(id: "switch", label: "Write to work-contact sellers", kind: .choice(["", "on", "off"]))],
        build: { v, _ in
            let sw = v.v("switch")
            return Run(argv: sw.isEmpty ? ["business"] : ["business", sw])
        })

    static let registered = Screen(
        id: "registered", title: "Registry brokers only",
        blurb: "Write only to brokers on a government registry: off unless you turn it on. Blank shows the current setting.",
        fields: [Field(id: "switch", label: "Registered brokers only", kind: .choice(["", "on", "off"]))],
        build: { v, _ in
            let sw = v.v("switch")
            return Run(argv: sw.isEmpty ? ["registered"] : ["registered", sw])
        })

    static let leakCheck = Screen(
        id: "password", title: "Leak check",
        blurb: "Is a password of yours in a known leak? Only 5 characters of its fingerprint leave your computer. "
            + "Blank skips the check.",
        fields: [Field(id: "password", label: "Password to check", kind: .secret)],
        build: { v, _ in Run(argv: ["password"], stdin: Run.lines([v.v("password")])) })

    static let update = Screen(
        id: "update", title: "Update check",
        blurb: "Which version this is, and how to get a newer one. It changes nothing itself.",
        fields: [],
        build: { _, _ in Run(argv: ["update"]) })
}
