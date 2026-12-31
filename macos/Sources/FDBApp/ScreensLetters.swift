// Writing and sending: the letter batch with its one-time warning, forms for brokers without email,
// the regional review, and the routines that send and read.

import Foundation

enum LetterScreens {

    static let letters = Screen(
        id: "letters", title: "Write letters",
        blurb: "Write deletion letters as drafts for the brokers on your list. The one-time warning — some companies may not "
            + "hold you yet, and the letter gives them your name and email — is answered here the first time, and never asked again.",
        // Paged by LettersPageView (sidebar and walkthrough alike): page 1 is
        // how many plus the kind filter, page 2 the other filters, and a
        // phone page only for Hong Kong and Taiwan. The warning is never a
        // field: it is asked as a confirmation dialog on Run, and this
        // hidden toggle is set only from its "Write anyway" button.
        fields: [
            Field(id: "limit", label: "How many letters", kind: .number, def: "20"),
            Field(id: "kindEnabled", label: "Only one kind of company", kind: .toggle),
            Field(id: "type", label: "Only one kind of company", kind: .choice(BrokerKinds.options),
                  help: BrokerKinds.help, choiceLabels: BrokerKinds.labels),
            Field(id: "match", label: "Only names containing", kind: .text,
                  help: "Only brokers whose name contains this text."),
            Field(id: "registered", label: "Only government-registry brokers", kind: .toggle,
                  help: "Only brokers on a government registry, for this run."),
            Field(id: "everything", label: "Everything, account included", kind: .toggle,
                  help: "Applies only to a platform named with \"Only names containing\": ask for all of it, your account included."),
            Field(id: "myNumber", label: "Include my own phone number", kind: .toggle),
            Field(id: "myPhone", label: "Your number, with country code", kind: .secret, help: "For HKJunkCall or Whoscall only; +852 or +886."),
            Field(id: "warning", label: "Write to them anyway?", kind: .toggle, defOn: false),
        ],
        build: { v, facts in
            var argv = ["letters", "--limit", v.v("limit")]
            if v.on("kindEnabled") && !v.v("type").isEmpty { argv += ["--type", v.v("type")] }
            if !v.v("match").isEmpty { argv += ["--match", v.v("match")] }
            if v.on("registered") { argv.append("--registered") }
            // --everything is for a platform named with --match only: a
            // stale tick with no name typed must not leak into a batch run.
            if v.on("everything") && !v.v("match").isEmpty { argv.append("--everything") }
            if v.on("myNumber") { argv.append("--my-number") }
            var answers: [String] = []
            if facts.warningNeeded { answers.append(v.on("warning") ? "y" : "n") }  // the tool asks only until the warning is answered
            if v.on("myNumber") { answers.append(v.v("myPhone")) }     // then once per HK/TW broker that needs it
            return Run(argv: argv, stdin: Run.lines(answers))
        },
        check: { v in
            guard let limit = Int(v.v("limit")), LetterLimit.range.contains(limit) else {
                return "How many letters must be between 1 and 20."
            }
            if v.on("kindEnabled") && v.v("type").isEmpty {
                return "Pick a kind, or choose “Any kind of company”."
            }
            if v.on("myNumber") && v.v("myPhone").isEmpty { return "Give your number, or turn the phone option off." }
            return nil
        })

    static let forms = Screen(
        id: "forms", title: "Forms for brokers without email",
        blurb: "Brokers with no email: their form and your details, ready to paste. After submitting each one, "
            + "record it with Sent. Limit 0 shows the forms already waiting.",
        fields: [
            Field(id: "limit", label: "How many forms", kind: .number, def: "10"),
            Field(id: "type", label: "Only one kind of company", kind: .choice(BrokerKinds.options),
                  help: BrokerKinds.help, choiceLabels: BrokerKinds.labels),
            Field(id: "match", label: "Only names containing", kind: .text),
            Field(id: "registered", label: "Only government-registry brokers", kind: .toggle),
        ],
        build: { v, _ in
            var argv = ["forms", "--limit", v.v("limit")]
            if !v.v("type").isEmpty { argv += ["--type", v.v("type")] }
            if !v.v("match").isEmpty { argv += ["--match", v.v("match")] }
            if v.on("registered") { argv.append("--registered") }
            return Run(argv: argv)
        },
        check: { v in Int(v.v("limit")) == nil ? "The limit must be a whole number." : nil })

    static let optoutAll = Screen(
        id: "optout-all", title: "Review & send a regional batch",
        blurb: "Review the brokers with documented coverage where you live, and send or save them together. "
            + "The tool asks its questions in order; answer them in the box below, one per line, in the order asked: "
            + "where you live (if no profile yet), your US state or Quebec (if asked), your country (EU/other), "
            + "then S to send and prepare forms, D for drafts only, or Enter to cancel. Extra lines are ignored; "
            + "a line of only a dot ends the answers.",
        fields: [
            Field(id: "preview", label: "Preview only: nothing saved or sent", kind: .toggle),
            Field(id: "everyone", label: "Also include sellers of work contacts", kind: .toggle),
            Field(id: "answers", label: "Answers, one per line", kind: .area, def: ""),  // D12: empty, not S
        ],
        build: { v, _ in
            var argv = ["optout-all"]
            if v.on("preview") { argv.append("--preview") }
            if v.on("everyone") { argv.append("--everyone") }
            let lines = v.v("answers").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            return Run(argv: argv, stdin: v.on("preview") ? nil : Run.lines(lines))
        })

    static let blankOptout = Screen(
        id: "optout", title: "Blank opt-out template",
        blurb: "Print a blank opt-out to copy and edit, without a profile or any sending. The template appears in the Log — "
            + "select it there and copy. Replace the brackets, and contact only a verified recipient.",
        fields: [
            Field(id: "region", label: "Region", kind: .choice(["cn", "hk", "mo", "tw", "general"]), def: "general"),
            Field(id: "lang", label: "Language", kind: .choice(["", "zh-Hans", "zh-Hant", "en", "pt"]),
                  help: "Blank: Simplified Chinese for cn, Traditional for hk/mo/tw, English for general."),
            Field(id: "kind", label: "Kind", kind: .choice(["marketing", "removal", "profile", "followup", "verify", "listing", "device"]), def: "marketing"),
        ],
        build: { v, _ in
            var argv = ["optout", v.v("region")]
            if !v.v("lang").isEmpty { argv += ["--lang", v.v("lang")] }
            argv += ["--kind", v.v("kind")]
            return Run(argv: argv)
        })

    static let recordSent = Screen(
        id: "sent", title: "Record sent by hand",
        blurb: "Record that you sent drafts yourself — the forms you submitted, letters you mailed. References separated by "
            + "spaces, or \"all\", or REF:LABEL when several emails wait for one request.",
        fields: [Field(id: "refs", label: "References", kind: .area, placeholder: "req-1a2b3c4d req-9f8e7d6c   —   or: all", required: true)],
        build: { v, _ in
            let refs = v.v("refs").split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init)
            return Run(argv: ["sent"] + refs)
        },
        check: { v in v.v("refs").isEmpty ? "Give references, or all." : nil })

    static let control = Screen(
        id: "control", title: "Browser or device control",
        blurb: "Open a reviewed browser control or call instructions for your location — for the brokers that can only be "
            + "answered by a setting in your own browser or phone.",
        fields: [Field(id: "name", label: "Which control", kind: .text, placeholder: "the company or service name", required: true)],
        build: { v, _ in Run(argv: ["control", v.v("name")]) },
        check: { v in v.v("name").isEmpty ? "Name the company or service." : nil })

    static let chase = Screen(
        id: "chase", title: "Chase the late ones",
        blurb: "Reminders for brokers whose days are up, and complaint routes for those that stonewalled. "
            + "Reminders are written to your drafts; complaint steps appear in the Log.",
        fields: [],
        build: { _, _ in Run(argv: ["chase"]) })

    static let send = Screen(
        id: "send", title: "Send what is waiting",
        blurb: "Send the drafts from your own mailbox, a few at a time. Uses the mailbox and Keychain password from the "
            + "Mailbox screen. Answer the first-time letters warning once on the Write letters screen, and it is never asked again.",
        fields: [
            Field(id: "limit", label: "How many letters", kind: .number, def: "20"),
        ],
        build: { v, _ in Run(argv: ["send", "--limit", v.v("limit")]) },
        check: { v in
            guard let limit = Int(v.v("limit")), LetterLimit.range.contains(limit) else {
                return "How many letters must be between 1 and 20."
            }
            return nil
        },
        notifies: true)

    static let auto = Screen(
        id: "auto", title: "The whole routine",
        blurb: "Write new letters, send what waits and read replies — the same routine the schedule runs. "
            + "Its words go to the Log; a reply or a refusal posts a notification.",
        fields: [
            Field(id: "limit", label: "New letters each run", kind: .number, def: "20"),
            Field(id: "send", label: "Also send", kind: .toggle, defOn: true),
            Field(id: "inbox", label: "Also read the inbox", kind: .toggle, defOn: true),
        ],
        build: { v, _ in
            var argv = ["auto", "--limit", v.v("limit")]
            if v.on("send") { argv.append("--send") }
            if v.on("inbox") { argv.append("--inbox") }
            return Run(argv: argv)
        },
        check: { v in Int(v.v("limit")) == nil ? "The limit must be a whole number." : nil },
        notifies: true)
}
