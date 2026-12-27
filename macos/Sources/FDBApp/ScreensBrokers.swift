// The broker list: what is on it, what to add or correct, and who to leave alone.

import Foundation

enum BrokerScreens {
    static let group = ScreenGroup(
        id: "brokers", name: "Broker list", systemImage: "list.bullet.rectangle",
        screens: [importList, add, find, types, fix, apps, telecom, skip])

    static let importList = Screen(
        id: "brokers-import", title: "Download the list",
        blurb: "Download the public list of data brokers and bring your list up to date. Your own corrections survive.",
        fields: [],
        build: { _, _ in Run(argv: ["brokers"]) })

    static let add = Screen(
        id: "add", title: "Add a broker by hand",
        blurb: "Add one broker the list does not have, by its privacy email address.",
        fields: [
            Field(id: "name", label: "Name", kind: .text),
            Field(id: "email", label: "Privacy email address", kind: .text),
            Field(id: "website", label: "Website", kind: .text, help: "Optional."),
        ],
        build: { v, _ in
            var argv = ["add", v.v("name"), v.v("email")]
            if !v.v("website").isEmpty { argv.append(v.v("website")) }
            return Run(argv: argv)
        },
        check: { v in
            if v.v("name").isEmpty || !Plausible.email(v.v("email")) { return "The tool needs a name and a real-looking email address." }
            return nil
        })

    static let find = Screen(
        id: "find", title: "Find brokers",
        blurb: "Look through the list by name, by type of company, by government registry, or by how a company takes an opt-out.",
        fields: [
            Field(id: "text", label: "Part of a name", kind: .text),
            Field(id: "registered", label: "Only government-registry brokers", kind: .toggle),
            Field(id: "type", label: "Only one type", kind: .text, placeholder: "e.g. people-search — run Types to see them"),
            Field(id: "optout", label: "Takes an opt-out how", kind: .choice(["", "email", "form", "listing", "device"])),
        ],
        build: { v, _ in
            var argv = ["find"]
            if !v.v("text").isEmpty { argv.append(v.v("text")) }
            if v.on("registered") { argv.append("--registered") }
            if !v.v("type").isEmpty { argv += ["--type", v.v("type")] }
            if !v.v("optout").isEmpty { argv += ["--optout", v.v("optout")] }
            return Run(argv: argv)
        })

    static let types = Screen(
        id: "types", title: "Types of company",
        blurb: "The types of company on your list, and the ways they take an opt-out. Read the Log for the answer.",
        fields: [],
        build: { _, _ in Run(argv: ["types"]) })

    static let fix = Screen(
        id: "fix", title: "Correct a broker",
        blurb: "Correct a broker's privacy email or request page when the list has it wrong. Re-reading the list never undoes it.",
        fields: [
            Field(id: "text", label: "Words matching only that broker", kind: .text),
            Field(id: "email", label: "Correct privacy email", kind: .text),
            Field(id: "page", label: "Correct request page", kind: .text),
            Field(id: "undo", label: "Drop my correction", kind: .toggle),
        ],
        build: { v, _ in
            var argv = ["fix", v.v("text")]
            if !v.v("email").isEmpty { argv += ["--email", v.v("email")] }
            if !v.v("page").isEmpty { argv += ["--page", v.v("page")] }
            if v.on("undo") { argv.append("--undo") }
            return Run(argv: argv)
        },
        check: { v in v.v("text").isEmpty ? "Name some words that match only that broker." : nil })

    static let apps = Screen(
        id: "apps", title: "App platforms (app-*)",
        blurb: "Social media, shops and big tech. Leave the mode blank and give a name to see their pages; "
            + "off avoids writing new letters or forms to any of them; on allows them when named with a match.",
        fields: [
            Field(id: "mode", label: "Mode", kind: .choice(["", "off", "on"])),
            Field(id: "text", label: "Part of a platform name", kind: .text, help: "For viewing their pages."),
        ],
        build: { v, _ in
            let mode = v.v("mode")
            if mode == "off" || mode == "on" { return Run(argv: ["apps", "--" + mode]) }
            var argv = ["apps"]
            if !v.v("text").isEmpty { argv.append(v.v("text")) }
            return Run(argv: argv)
        })

    static let telecom = Screen(
        id: "telecom", title: "Phone company",
        blurb: "Your phone company in the US or Canada: stop it selling, sharing and marketing with your data. "
            + "Blank name shows them all. With your carrier named, the tool asks for the number you have with it — "
            + "blank leaves it out.",
        fields: [
            Field(id: "text", label: "Your carrier or brand", kind: .text, placeholder: "e.g. Bell, Visible"),
            Field(id: "phone", label: "The number you have with it", kind: .text),
            Field(id: "drop", label: "It is not mine: write nothing new to it", kind: .toggle),
        ],
        build: { v, _ in
            var argv = ["telecom"]
            if !v.v("text").isEmpty { argv.append(v.v("text")) }
            if !v.v("phone").isEmpty { argv += ["--phone", v.v("phone")] }
            if v.on("drop") { argv.append("--drop") }
            // The tool asks for the number only when the carrier is named, --phone is absent and none is saved.
            let asks = !v.v("text").isEmpty && v.v("phone").isEmpty && !v.on("drop")
            return Run(argv: argv, stdin: asks ? Run.lines([v.v("phone")]) : nil)
        })

    static let skip = Screen(
        id: "skip", title: "Skip brokers",
        blurb: "Never write to brokers whose name contains this text. With a req-... reference, leave out the broker of an "
            + "unsent first letter, or set aside what waits for that request (REF:LABEL for one of several).",
        fields: [
            Field(id: "text", label: "Name text, or a req-... reference", kind: .text),
            Field(id: "undo", label: "Stop skipping", kind: .toggle),
        ],
        build: { v, _ in
            var argv = ["skip", v.v("text")]
            if v.on("undo") { argv.append("--undo") }
            return Run(argv: argv)
        },
        check: { v in v.v("text").isEmpty ? "Give the text or reference." : nil })
}
