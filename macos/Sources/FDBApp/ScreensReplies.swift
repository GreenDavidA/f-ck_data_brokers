// Reading what brokers answer, and the follow-through: answers, broken forms, teaching a misread,
// and the two ways to see where everything stands.

import Foundation

enum ReplyScreens {
    static let group = ScreenGroup(
        id: "replies", name: "Replies", systemImage: "envelope.open",
        screens: [inbox, reply, noid, formproblem, checkform, teach, share])

    static let inbox = Screen(
        id: "inbox", title: "Check inbox",
        blurb: "Read the brokers' replies straight from your own mailbox; it only looks. New replies post a notification.",
        fields: [Field(id: "json", label: "Answer as JSON", kind: .toggle, defOn: true)],
        build: { v, _ in Run(argv: v.on("json") ? ["inbox", "--json"] : ["inbox"]) },
        notifies: true)

    static let reply = Screen(
        id: "reply", title: "Answer a reply",
        blurb: "Read a broker reply and get your answer. Paste it below — the tool reads until a line containing only a dot. "
            + "If the reply does not mention its req-... reference, give it in the last field and the tool will not have to ask. "
            + "A file with the reply text works instead of pasting.",
        fields: [
            Field(id: "ref", label: "Reference (req-...)", kind: .text, help: "Blank if the reply contains it."),
            Field(id: "file", label: "File with the reply text", kind: .text, help: "Instead of pasting."),
            Field(id: "paste", label: "The reply", kind: .area),
            Field(id: "refIfMissing", label: "Reference if the reply does not say", kind: .text),
        ],
        build: { v, _ in
            if !v.v("file").isEmpty {
                var argv = ["reply"]
                if !v.v("ref").isEmpty { argv.append(v.v("ref")) }
                argv.append(v.v("file"))
                return Run(argv: argv)
            }
            var argv = ["reply"]
            if !v.v("ref").isEmpty { argv.append(v.v("ref")) }
            var answers = [v.v("paste"), "."]  // the dot on its own line ends the paste
            if v.v("ref").isEmpty && !v.v("refIfMissing").isEmpty { answers.append(v.v("refIfMissing")) }
            return Run(argv: argv, stdin: Run.lines(answers))
        },
        check: { v in v.v("paste").isEmpty && v.v("file").isEmpty ? "Paste the reply, or give the file with it." : nil })

    static let noid = Screen(
        id: "noid", title: "Carry on without ID",
        blurb: "A form demanded your ID: carry the request on without it.",
        fields: [Field(id: "ref", label: "Reference", kind: .text, placeholder: "req-xxxxxxxx")],
        build: { v, _ in Run(argv: ["noid", v.v("ref")]) },
        check: { v in v.v("ref").isEmpty ? "Give the req-... reference." : nil })

    static let formproblem = Screen(
        id: "formproblem", title: "A form went wrong",
        blurb: "Draft a follow-up for a broken form or verification link, decline extra details, or resume a form on hold.",
        fields: [
            Field(id: "ref", label: "Reference", kind: .text, placeholder: "req-xxxxxxxx"),
            Field(id: "reason", label: "What happened", kind: .choice(["broken", "details", "retry"]),
                  help: "broken: failed form or link. details: decline extra information. retry: resume a form on hold.", def: "broken"),
        ],
        build: { v, _ in Run(argv: ["formproblem", v.v("ref"), v.v("reason")]) },
        check: { v in v.v("ref").isEmpty ? "Give the req-... reference." : nil })

    static let checkform = Screen(
        id: "checkform", title: "Check a form's fields",
        blurb: "Read the fields a page marks as required, without testing submission. Give another page of their form "
            + "if the one on record is wrong.",
        fields: [
            Field(id: "ref", label: "Reference", kind: .text, placeholder: "req-xxxxxxxx"),
            Field(id: "url", label: "Another page of their form", kind: .text),
        ],
        build: { v, _ in
            var argv = ["checkform", v.v("ref")]
            if !v.v("url").isEmpty { argv.append(v.v("url")) }
            return Run(argv: argv)
        },
        check: { v in v.v("ref").isEmpty ? "Give the req-... reference." : nil })

    static let teach = Screen(
        id: "teach", title: "Teach a misread",
        blurb: "It misread a reply: tell it what a few words meant, and it reads the next one itself. "
            + "Run Share afterwards to give your rules to everyone.",
        fields: [
            Field(id: "kind", label: "What the reply meant", kind: .text, placeholder: "e.g. done, refused"),
            Field(id: "phrase", label: "The words it should key on", kind: .text),
        ],
        build: { v, _ in Run(argv: ["teach", v.v("kind"), v.v("phrase")]) },
        check: { v in v.v("kind").isEmpty || v.v("phrase").isEmpty ? "Give both the meaning and the phrase." : nil })

    static let share = Screen(
        id: "share", title: "Share your rules",
        blurb: "Print what you taught it, with nothing about you in it, to post as an issue. Read the Log for the text.",
        fields: [],
        build: { _, _ in Run(argv: ["share"]) })
}

enum SeeScreens {
    static let group = ScreenGroup(
        id: "see", name: "See where things stand", systemImage: "eye",
        screens: [list, status, more])

    static let list = Screen(
        id: "list", title: "Every request on one line",
        blurb: "Every request with the broker's own number for it. Hide the companies and numbers to share the list, "
            + "or write it to status.html to read in a browser. Note the broker's own number by hand with Theirs.",
        fields: [
            Field(id: "text", label: "Only names containing", kind: .text),
            Field(id: "page", label: "Page", kind: .number, def: "1"),
            Field(id: "hide", label: "Hide companies and numbers (to share)", kind: .toggle),
            Field(id: "html", label: "Write status.html in the outbox", kind: .toggle),
            Field(id: "theirsRef", label: "Theirs: reference", kind: .text),
            Field(id: "theirsNumber", label: "Theirs: the broker's number", kind: .text),
        ],
        build: { v, _ in
            var argv = ["list"]
            if !v.v("text").isEmpty { argv.append(v.v("text")) }
            if v.v("page") != "1" { argv += ["--page", v.v("page")] }
            if v.on("hide") { argv.append("--hide") }
            if v.on("html") { argv.append("--html") }
            if !v.v("theirsRef").isEmpty && !v.v("theirsNumber").isEmpty {
                argv += ["--theirs", v.v("theirsRef"), v.v("theirsNumber")]
            }
            return Run(argv: argv)
        },
        check: { v in
            if v.v("theirsRef").isEmpty != v.v("theirsNumber").isEmpty { return "Theirs needs both a reference and a number." }
            return Int(v.v("page")) == nil ? "The page must be a whole number." : nil
        })

    static let status = Screen(
        id: "status", title: "Status",
        blurb: "Where things stand, as the tool tells it. The Dashboard shows the same records more kindly; "
            + "this is the raw answer.",
        fields: [Field(id: "json", label: "Answer as JSON", kind: .toggle, defOn: true)],
        build: { v, _ in Run(argv: v.on("json") ? ["status", "--json"] : ["status"]) })

    static let more = Screen(
        id: "more", title: "More privacy steps",
        blurb: "Free privacy steps and links for brokers that use browser or device IDs. Read the Log for the list.",
        fields: [],
        build: { _, _ in Run(argv: ["more"]) })
}
