// The first-run walkthrough as a wizard: a welcome screen, then four steps in a two-pane layout
// (step list on the left, the current step on the right). Every step renders its form inline in
// the pane — there are no sheets or modals in the walkthrough.
// Progress counts steps actually Done or Skipped, never position. Done is state.json / mail.json
// truth, re-checked on every render; a skip never hides a step that is done. Nothing here mentions
// the terminal — this window is the whole experience.

import SwiftUI

/// The wizard pane's header, shared by the step panes and the details pages:
/// overall progress, then icon, title and blurb.
struct WalkthroughHeader: View {
    let completed: Int
    let total: Int
    var pageText: String? = nil
    let icon: String
    let title: String
    let blurb: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: Double(completed), total: Double(total))
                Text("\(completed) of \(total) done" + (pageText.map { " · \($0)" } ?? ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title).foregroundStyle(.tint).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title2.bold())
                    Text(blurb).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct WalkthroughView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    @ObservedObject var config: Config

    @State private var started = false
    @State private var selectedStep: WalkthroughStep? = .details
    // The details step is a form in the wizard pane, not a sheet: its fields live here.
    @State private var profileText: [String: String] = [:]
    @State private var profileToggles: [String: Bool] = [:]
    /// One entry, one list: the top address is the first one (letters are sent
    /// from it, brokers reply there); the rest are the addresses brokers may
    /// hold. Sorted with the arrow buttons, removed with the trash.
    @State private var emailEntries: [String] = []
    @State private var newEmail = ""
    @State private var profileRefusal = ""
    @State private var profileResult = ""
    @State private var profilePage = 0
    // The domains page's enable checkboxes: off disables the entry box.
    // Saved values start enabled (and prefilled); turning one off clears
    // its saved value on save, as a dash would.
    @State private var aliasDomainEnabled = false
    @State private var ownDomainEnabled = false
    @State private var savedAliasDomain = ""
    @State private var savedOwnDomain = ""
    // Page 4 duplicates the mailing location, by default the same as page 3.
    @State private var sameAsMailing = true
    @State private var jurisdictionText: [String: String] = [:]
    /// The saved place, kept when a re-entered wizard's jurisdiction page
    /// still derives the mailing location's place: a prefilled save must
    /// not silently change the law the letters quote.
    @State private var preservedPlace = ""
    @State private var jurisdictionEdited = false
    /// The list download is automatic, once per wizard appearance — not a step
    /// the user has to ask for.
    @State private var listAttempted = false
    // The mailbox step is inline, like the details step: its fields live here.
    @State private var mailboxText: [String: String] = [:]
    @State private var mailboxToggles: [String: Bool] = [:]
    @State private var mailboxRefusal = ""
    @State private var mailboxResult = ""
    @State private var mailboxPage = 0
    @State private var suggestedSMTPServer = ""
    @State private var suggestedIMAPServer = ""
    // Letters and send, inline too: one shared form state, re-seeded
    // per screen so switching steps never leaks values across.
    @State private var inlineText: [String: String] = [:]
    @State private var inlineToggles: [String: Bool] = [:]
    @State private var inlineRefusal = ""
    @State private var inlineResult = ""
    @State private var inlineSeededID = ""
    @State private var showInlineWarning = false
    /// The letters step is paged like the sidebar screen (LettersPageView);
    /// reset whenever the inline form is re-seeded.
    @State private var lettersPage = 0
    /// Letters written, not yet reviewed: the step pauses here instead of
    /// advancing to Send, as the CLI prints its send page for review
    /// before "send" is run. Reset whenever the inline form is re-seeded.
    @State private var lettersReviewed = false
    /// The in-app review of the drafts just written (SendPageView).
    @State private var showSendPage = false

    /// The details entry as four short pages, so each page fits the pane
    /// with its labels visible and the footer never clipped: identity,
    /// then the optional domains, then the mailing address, then the
    /// legal jurisdiction.
    private static let profilePages: [(title: String, ids: [String])] = [
        ("Name and email", ["name", "email", "email2", "reply_only"]),
        ("Your domains (optional)", ["alias_domain", "own_domain"]),
        ("Mailing location", ["country", "region", "city"]),
        ("Legal jurisdiction location", ["country", "region", "city"]),
    ]

    /// A setup has started once any step is Done or Skipped.
    private var setupStarted: Bool {
        WalkthroughStep.allCases.contains { step in
            (summary.map { step.isDone(summary: $0, mail: mail) } ?? false)
                || WalkthroughSkip.skipped.contains(step.id)
        }
    }

    /// Continue: pick up at the first step that is not actually Done —
    /// a skipped step is unfinished work, not a finished one. A fresh
    /// start begins at Your details.
    private func beginWalkthrough() {
        selectedStep = summary.flatMap { Walkthrough.firstUnfinished(summary: $0, mail: mail) } ?? .details
        started = true
    }

    /// Restart: back to Your details with skipped steps forgotten. Saved
    /// details stay — the app never writes or deletes the tool's records;
    /// clearing a saved value goes through the CLI's "-" answers.
    private func restartWalkthrough() {
        WalkthroughSkip.clearAll()
        profilePage = 0
        mailboxPage = 0
        selectedStep = .details
        started = true
    }

    private var stepIndex: Int {
        WalkthroughStep.allCases.firstIndex(of: selectedStep ?? .details) ?? 0
    }

    private var finished: Bool { selectedStep == nil }

    private var summary: Summary? {
        if case .loaded(let summary) = records.load { return summary }
        return nil
    }

    private var mail: MailFacts { MailFacts.load(fromPath: config.mailFile) }

    private var completedCount: Int {
        // Only Done and Skipped count as finished; "In Progress" is a
        // not-yet-done step the user is looking at, not a completed one.
        WalkthroughStep.allCases.filter {
            ["Done", "Skipped"].contains(status(of: $0, isCurrent: $0 == selectedStep))
        }.count
    }

    private func status(of step: WalkthroughStep, isCurrent: Bool) -> String {
        if let summary, step.isDone(summary: summary, mail: mail) { return "Done" }
        if WalkthroughSkip.skipped.contains(step.id) { return "Skipped" }
        return isCurrent ? "In Progress" : "Not done"
    }

    private func statusIcon(_ status: String) -> String {
        switch status {
        case "Done": return "checkmark.circle.fill"
        case "Skipped": return "arrow.forward.circle"
        case "In Progress": return "circle.fill"
        default: return "circle"
        }
    }

    var body: some View {
        if !started {
            welcome
        } else if finished {
            completion
        } else {
            wizard
        }
    }

    // MARK: Welcome

    private var welcome: some View {
        VStack(spacing: 18) {
            Image(systemName: "paperplane")
                .font(.system(size: 52, weight: .medium))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
            Text("Welcome to Fuck Data Brokers").font(.largeTitle.bold())
            Text("Data brokers sell your name, address and habits to strangers. This app writes them "
                + "proper removal letters, in your name, and follows up until they say they deleted you.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(WalkthroughStep.allCases) { step in
                    HStack(spacing: 10) {
                        Image(systemName: ScreenIcon.forID(step.destination))
                            .foregroundStyle(.tint).frame(width: 24)
                        Text(step.title)
                            .font(.callout)
                        if step.optional {
                            Text("(optional)").foregroundStyle(.secondary).font(.callout)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            Text("Four short steps, a few minutes. The broker list downloads itself once your details "
                + "are saved. Everything stays on this Mac, and you can skip any step and come back to it later.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            HStack(spacing: 12) {
                Button("Skip for now") {
                    config.walkthroughDismissed = true
                    config.showWalkthrough = false
                }
                if setupStarted {
                    Button("Restart") { restartWalkthrough() }
                }
                Button(setupStarted ? "Continue" : "Get started") { beginWalkthrough() }
                    .buttonStyle(.borderedProminent)
            }
            if setupStarted {
                Text("Continue picks up at the first unfinished step. Restart goes back to Your details and "
                    + "forgets skipped steps — your saved details stay as they are.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }
            Text("Skipping leaves the Dashboard empty until you set up your details — you can reopen setup any time from Settings.")
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Wizard

    private var wizard: some View {
        let step = WalkthroughStep.allCases[stepIndex]
        // NavigationSplitView, not HSplitView: the column width below only takes
        // effect in a split view, and an HSplitView split the window 50/50.
        return NavigationSplitView {
            List(selection: $selectedStep) {
                ForEach(WalkthroughStep.allCases) { listed in
                    HStack(spacing: 8) {
                        Image(systemName: statusIcon(status(of: listed, isCurrent: listed == selectedStep)))
                            .foregroundStyle(status(of: listed, isCurrent: listed == selectedStep) == "Done" ? .green
                                : (status(of: listed, isCurrent: listed == selectedStep) == "In Progress" ? Design.accent : .secondary))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(listed.title).font(.callout)
                            Text(status(of: listed, isCurrent: listed == selectedStep)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tag(listed)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 240, ideal: 256, max: 320)
        } detail: {
            if step == .details {
                // The first step is the prerequisite for everything else, so it gets its
                // fields here instead of a sheet: no Skip, only Exit (back to the
                // Dashboard) or Next (save, then move on).
                profileForm
            } else if step == .mailbox {
                // Inline too, not a sheet: the provider-conditional fields
                // (servers, or an OAuth client ID, a tenant only for
                // Microsoft) render here, with Save instead of a Run.
                mailboxForm
            } else if step == .letters, let screen = Catalog.screens.first(where: { $0.id == step.destination }) {
                // The letters step is paged, as on the sidebar screen:
                // how many and which kind, then the filters, then the
                // phone page for Hong Kong and Taiwan only.
                lettersInlineForm(step: step, screen: screen)
            } else if let screen = Catalog.screens.first(where: { $0.id == step.destination }) {
                // Send, inline too, not a sheet: the same FieldControls,
                // with the primary button running the screen's own
                // build/check instead of opening a modal.
                inlineForm(step: step, screen: screen)
            } else {
                ContentUnavailableView("Nothing selected", systemImage: "sidebar.left",
                                       description: Text("Pick something from the list."))
            }
        }
        .onAppear { autoDownloadListIfNeeded() }
    }

    /// Re-entering the wizard with a saved profile but no list (for
    /// example after quitting mid-setup): the list downloads itself,
    /// once, without a step or a button.
    private func autoDownloadListIfNeeded() {
        guard !listAttempted, let summary, summary.hasProfile, summary.placeValid,
              !summary.hasList, !tool.busy else { return }
        listAttempted = true
        Task {
            _ = await tool.run(["brokers"])
            records.refresh()
        }
    }

    // MARK: Details, inline

    private var profileForm: some View {
        let page = Self.profilePages[min(profilePage, Self.profilePages.count - 1)]
        return VStack(alignment: .leading, spacing: 16) {
            WalkthroughHeader(completed: completedCount, total: WalkthroughStep.allCases.count,
                              pageText: "page \(profilePage + 1) of \(Self.profilePages.count)",
                              icon: ScreenIcon.forID("setup-profile"), title: "Your details", blurb: page.title)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                if profilePage == 0 {
                    profileControl(YouScreens.profile.fields.first { $0.id == "name" }!)
                    emailSection
                    // "First address is new" is not asked during first-time setup:
                    // it only matters once letters are written, and setup can be
                    // re-run later from the sidebar, which redrafts them. The
                    // toggle lives on the Your details screen there. The two
                    // domain fields have their own page (page 2), with
                    // enable checkboxes.
                } else if profilePage == 1 {
                    domainsPage
                } else if profilePage == 3 {
                    jurisdictionPage
                } else {
                    ForEach(YouScreens.profile.fields.filter { page.ids.contains($0.id) }) { field in
                        profileControl(field)
                    }
                }
                }
                .frame(maxWidth: 560, alignment: .leading)
            }
            if !profileRefusal.isEmpty {
                Notice(kind: .warning, text: profileRefusal)
            }
            if !profileResult.isEmpty {
                Notice(kind: .success, text: profileResult)
            }
            HStack(spacing: 12) {
                if profilePage == 0 {
                    Button("Exit") {
                        config.walkthroughDismissed = true
                        config.showWalkthrough = false
                    }
                    .buttonStyle(.borderless)
                } else {
                    Button("Back") { profilePage -= 1 }
                        .buttonStyle(.borderless)
                }
                Spacer()
                if tool.busy { ProgressView().controlSize(.small) }
                Button(profilePage + 1 < Self.profilePages.count ? "Next" : "Save and continue") {
                    nextProfilePage()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(tool.busy)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { seedProfile() }
    }

    // MARK: Letters and send, inline

    private func inlineForm(step: WalkthroughStep, screen: Screen) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            WalkthroughHeader(completed: completedCount, total: WalkthroughStep.allCases.count,
                              icon: ScreenIcon.forID(screen.id), title: step.title, blurb: step.blurb)
            Text(step.detail).font(.callout).foregroundStyle(.secondary)
            if screen.id == "send" && records.facts.warningNeeded {
                // Same banner as the sidebar Send screen (D2): no extra field,
                // the warning is answered once on Write letters.
                Notice(kind: .warning, text: "Some of these companies may not have you yet. This letter gives them your name and email. "
                    + "New first letters will be held until you answer this once on the Write letters screen; follow-ups still go.")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(screen.fields) { field in
                        inlineControl(field, screen: screen)
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
            }
            if !inlineRefusal.isEmpty {
                Notice(kind: .warning, text: inlineRefusal)
            }
            if !inlineResult.isEmpty {
                Notice(kind: .success, text: inlineResult)
            }
            HStack(spacing: 12) {
                Button("Back") { selectedStep = WalkthroughStep.allCases[stepIndex - 1] }
                    .buttonStyle(.borderless)
                Spacer()
                Button("Skip this step") { advance() }
                Button(step.actionTitle) { runInline(step: step, screen: screen) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(tool.busy)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { seedInline(screen) }
        .confirmationDialog("Write to them anyway?", isPresented: $showInlineWarning) {
            Button("Write anyway", role: .destructive) {
                inlineToggles["warning"] = true
                runInline(step: step, screen: screen)
            }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("Some companies may not have you yet. This letter gives them your name and email. "
                + "Writing anyway records this once — it will not be asked again.")
        }
    }

    private func inlineValues(_ screen: Screen) -> Values {
        var values = Values(text: [:], toggles: [:])
        for field in screen.fields {
            values.text[field.id] = inlineText[field.id] ?? field.def
            values.toggles[field.id] = inlineToggles[field.id] ?? field.defOn
        }
        return values
    }

    private func lettersInlineForm(step: WalkthroughStep, screen: Screen) -> some View {
        let pages = LettersPages.pages(place: summary?.place ?? "")
        let page = pages[min(lettersPage, pages.count - 1)]
        let isLast = lettersPage + 1 >= pages.count
        return VStack(alignment: .leading, spacing: 16) {
            WalkthroughHeader(completed: completedCount, total: WalkthroughStep.allCases.count,
                              pageText: "page \(lettersPage + 1) of \(pages.count)",
                              icon: ScreenIcon.forID(screen.id), title: step.title, blurb: page.title)
            Text(step.detail).font(.callout).foregroundStyle(.secondary)
            ScrollView {
                LettersPageView(screen: screen, text: $inlineText, toggles: $inlineToggles,
                                place: summary?.place ?? "", page: page)
                    .frame(maxWidth: 560, alignment: .leading)
            }
            if !inlineRefusal.isEmpty {
                Notice(kind: .warning, text: inlineRefusal)
            }
            if !inlineResult.isEmpty {
                Notice(kind: .success, text: inlineResult)
            }
            HStack(spacing: 12) {
                Button("Back") {
                    if lettersPage > 0 { lettersPage -= 1 }
                    else { selectedStep = WalkthroughStep.allCases[stepIndex - 1] }
                }
                .buttonStyle(.borderless)
                Spacer()
                if lettersReviewed {
                    Button("Review drafts") { showSendPage = true }
                        .buttonStyle(.borderless)
                    Button("Continue") { advance() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                } else {
                    Button("Skip this step") { advance() }
                    if isLast {
                        Button(step.actionTitle) { runInline(step: step, screen: screen) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(tool.busy)
                    } else {
                        Button("Next") { nextLettersPage() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(tool.busy)
                    }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sheet(isPresented: $showSendPage) {
            SendPageView(fileURL: URL(fileURLWithPath: config.sendPageFile))
        }
        .onAppear { seedInline(screen) }
        .confirmationDialog("Write to them anyway?", isPresented: $showInlineWarning) {
            Button("Write anyway", role: .destructive) {
                inlineToggles["warning"] = true
                runInline(step: step, screen: screen)
            }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("Some companies may not have you yet. This letter gives them your name and email. "
                + "Writing anyway records this once — it will not be asked again.")
        }
    }

    private func nextLettersPage() {
        let pages = LettersPages.pages(place: summary?.place ?? "")
        let page = pages[min(lettersPage, pages.count - 1)]
        if let problem = LettersValidation.nextRefusal(page: page, text: inlineText, toggles: inlineToggles) {
            inlineRefusal = problem
            inlineResult = ""
            return
        }
        inlineRefusal = ""
        lettersPage += 1
    }

    private func seedInline(_ screen: Screen) {
        guard inlineSeededID != screen.id else { return }
        inlineSeededID = screen.id
        inlineText = [:]
        inlineToggles = [:]
        inlineRefusal = ""
        inlineResult = ""
        lettersPage = 0
        lettersReviewed = false
        for field in screen.fields where field.kind != .toggle {
            inlineText[field.id] = field.def
        }
        for field in screen.fields where field.kind == .toggle {
            inlineToggles[field.id] = field.defOn
        }
    }

    @ViewBuilder
    private func inlineControl(_ field: Field, screen: Screen) -> some View {
        // The Send step's "How many letters" is the shared 1–20
        // stepper, as on the sidebar Send screen.
        if screen.id == "send" && field.id == "limit" {
            LetterLimitControl(label: field.label,
                value: Binding(get: { inlineText[field.id] ?? field.def },
                               set: { inlineText[field.id] = $0 }))
        } else {
            FieldControl(field: field,
                         textValue: Binding(get: { inlineText[field.id] ?? field.def },
                                            set: { inlineText[field.id] = $0 }),
                         toggleValue: Binding(get: { inlineToggles[field.id] ?? field.defOn },
                                              set: { inlineToggles[field.id] = $0 }),
                         labelAbove: true)
        }
    }

    private func runInline(step: WalkthroughStep, screen: Screen) {
        // First-time warning as a yes/no dialog, as on the sidebar screen:
        // "Write anyway" sets the toggle and re-enters; "Not yet" runs
        // nothing, as answering n at the CLI writes nothing.
        if screen.id == "letters" && records.facts.warningNeeded && !(inlineToggles["warning"] ?? false) {
            showInlineWarning = true
            return
        }
        let values = inlineValues(screen)
        inlineRefusal = screen.check(values) ?? ""
        if !inlineRefusal.isEmpty { inlineResult = ""; return }
        inlineResult = ""
        let built = screen.build(values, records.facts)
        let secrets = screen.fields.filter { $0.kind == .secret }
            .compactMap { inlineText[$0.id] }.filter { !$0.isEmpty }
        let before = summary
        Task {
            let result = await tool.run(built.argv, stdin: built.stdin, secrets: secrets)
            records.refresh()
            if screen.notifies { Notify.fromRun(before: before, after: summary, result: result) }
            if step == .letters && result.ok, let summary, step.isDone(summary: summary, mail: mail) {
                // Pause for review: the CLI prints its send page after
                // `letters` and the user reads the drafts before `send`.
                // Advancing straight to Send would skip that step.
                lettersReviewed = true
                inlineResult = "Drafts written. Review them on the send page before sending — nothing has been sent yet."
            } else if result.ok, let summary, step.isDone(summary: summary, mail: mail) {
                selectedStep = stepIndex + 1 < WalkthroughStep.allCases.count
                    ? WalkthroughStep.allCases[stepIndex + 1] : nil
            } else if result.ok {
                inlineResult = "It ran, but this step is not done yet — its words are in the Log."
            } else {
                inlineRefusal = "It stopped (exit \(result.status)) — its words are in the Log."
            }
        }
    }

    // MARK: Mailbox, inline

    /// SMTP and IMAP on different pages, as the CLI asks for them in
    /// separate blocks. Each page has its own "Save … password"
    /// checkbox revealing that page's password field. OAuth providers
    /// ask for a client ID instead, tenant only for Microsoft, so they
    /// fit on one page; clear asks for nothing else.
    private var mailboxPages: [(title: String, ids: [String])] {
        let addressPage = ("Email address", ["mailbox_address", "mailbox_other_email", "provider"])
        switch mailboxText["provider"] ?? "smtp" {
        case "graph":
            return [addressPage, ("Sign-in", ["oauth_id", "tenant", "remember"])]
        case "gmail":
            return [addressPage, ("Sign-in", ["oauth_id", "remember"])]
        case "clear":
            return [("Mailbox", ["provider"])]
        default:
            return [addressPage,
                    ("Sending (SMTP)", ["smtp_user", "smtp_server", "smtp_security",
                                        "smtp_password", "save_smtp"]),
                    ("Reading (IMAP)", ["imap_user", "imap_server", "imap_security",
                                        "imap_password", "save_imap", "ca"])]
        }
    }

    private var mailboxPageIndex: Int { min(mailboxPage, mailboxPages.count - 1) }

    private var mailboxForm: some View {
        let page = mailboxPages[mailboxPageIndex]
        let isLast = mailboxPageIndex + 1 >= mailboxPages.count
        return VStack(alignment: .leading, spacing: 16) {
            WalkthroughHeader(completed: completedCount, total: WalkthroughStep.allCases.count,
                              pageText: "page \(mailboxPageIndex + 1) of \(mailboxPages.count)",
                              icon: ScreenIcon.forID("setup-mail"), title: WalkthroughStep.mailbox.title,
                              blurb: page.title)
            Text(WalkthroughStep.mailbox.detail).font(.callout).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                ForEach(YouScreens.visibleFields(YouScreens.mailbox.fields,
                                                 provider: mailboxText["provider"] ?? "smtp",
                                                 toggles: mailboxToggles, text: mailboxText)
                            .filter { page.ids.contains($0.id) }) { field in
                    mailboxControl(field)
                }
                }
                .frame(maxWidth: 560, alignment: .leading)
            }
            if !mailboxRefusal.isEmpty {
                Notice(kind: .warning, text: mailboxRefusal)
            }
            if !mailboxResult.isEmpty {
                Notice(kind: .success, text: mailboxResult)
            }
            HStack(spacing: 12) {
                if mailboxPageIndex == 0 {
                    Button("Back") { selectedStep = WalkthroughStep.allCases[stepIndex - 1] }
                        .buttonStyle(.borderless)
                } else {
                    Button("Back") { mailboxPage -= 1 }
                        .buttonStyle(.borderless)
                }
                Spacer()
                Button("Skip this step") { advance() }
                if isLast {
                    Button("Save and continue") { saveMailbox() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(tool.busy)
                } else {
                    Button("Next") { nextMailboxPage() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(tool.busy)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { seedMailbox() }
    }

    private var mailboxValues: Values {
        var values = Values(text: [:], toggles: [:])
        for field in YouScreens.mailbox.fields {
            values.text[field.id] = mailboxText[field.id] ?? field.def
            values.toggles[field.id] = mailboxToggles[field.id] ?? field.defOn
        }
        return values
    }

    /// This page's own requirement before Next: the server field on the
    /// sending and reading pages. Validated on tap, as a refusal notice,
    /// not as a live label. The last page is validated on save.
    private var mailboxPageProblem: String? {
        guard mailboxText["provider"] ?? "smtp" != "clear" else { return nil }
        switch mailboxPageIndex {
        case 0:
            if MailServers.isOther(mailboxText["mailbox_address"] ?? "")
                && !Plausible.email(mailboxText["mailbox_other_email"] ?? "") {
                return "Give the email address for Other."
            }
            return nil
        case 1:
            return ["smtp", "bridge"].contains(mailboxText["provider"] ?? "smtp")
                && (mailboxText["smtp_server"] ?? "").isEmpty ? "Give the SMTP server." : nil
        case 2:
            return ["smtp", "bridge"].contains(mailboxText["provider"] ?? "smtp")
                && (mailboxText["imap_server"] ?? "").isEmpty ? "Give the IMAP server." : nil
        default: return nil
        }
    }

    private func nextMailboxPage() {
        if let problem = mailboxPageProblem {
            mailboxRefusal = problem
            mailboxResult = ""
            return
        }
        mailboxRefusal = ""
        mailboxPage += 1
    }

    private func seedMailbox() {
        if mailboxText.isEmpty {
            for field in YouScreens.mailbox.fields where field.kind != .toggle {
                mailboxText[field.id] = field.def
            }
            for field in YouScreens.mailbox.fields where field.kind == .toggle {
                mailboxToggles[field.id] = field.defOn
            }
            if let first = summary?.emails.first {
                mailboxText["mailbox_address"] = first
                mailboxText["provider"] = MailServers.identifiedProvider(for: first)
            }
            if let saved = SavedMailSettings.load(fromPath: config.mailFile),
               saved.email.caseInsensitiveCompare(summary?.email ?? "") == .orderedSame {
                // Re-entering restores the saved mailbox, as the CLI's
                // setup --mail does; passwords stay blank (Keychain).
                applySavedMailbox(saved)
            } else {
                applyMailSuggestion(provider: mailboxText["provider"] ?? "smtp")
            }
        }
    }

    private func applySavedMailbox(_ saved: SavedMailSettings) {
        mailboxText["provider"] = saved.provider
        mailboxText["ca"] = saved.ca
        mailboxText["oauth_id"] = saved.clientID
        mailboxText["tenant"] = saved.tenant
        mailboxToggles["remember"] = saved.remember
        mailboxToggles["save_smtp"] = saved.remember
        mailboxToggles["save_imap"] = saved.remember
        if (summary?.emails ?? []).contains(saved.email) {
            mailboxText["mailbox_address"] = saved.email
        } else {
            mailboxText["mailbox_address"] = MailServers.otherSentinel
            mailboxText["mailbox_other_email"] = saved.email
        }
        applySavedSide(side: "smtp", server: saved.smtpServer, security: saved.smtpSecurity, user: saved.smtpUser)
        applySavedSide(side: "imap", server: saved.imapServer, security: saved.imapSecurity, user: saved.imapUser)
    }

    private func applySavedSide(side: String, server: String, security: String, user: String) {
        mailboxText[side + "_server"] = server
        mailboxText[side + "_security"] = security
        mailboxText[side + "_user"] = user
        if side == "smtp" { suggestedSMTPServer = server } else { suggestedIMAPServer = server }
    }

    private func resolvedMailboxAddress() -> String {
        if MailServers.isOther(mailboxText["mailbox_address"] ?? "") {
            return (mailboxText["mailbox_other_email"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return mailboxText["mailbox_address"] ?? ""
    }

    /// Fill one side from its address, as the CLI's configure does. User
    /// always follows the address; server/security follow only when
    /// forced (seed, provider change) or the current server is still the
    /// last suggestion — a hand-edited server stays as-is.
    private func applyMailboxSideSuggestion(side: String, provider: String, force: Bool) {
        guard ["smtp", "bridge"].contains(provider) else { return }
        let email = resolvedMailboxAddress()
        guard !email.isEmpty, let suggestion = MailServers.suggestion(for: email, provider: provider) else { return }
        let serverKey = side + "_server", securityKey = side + "_security", userKey = side + "_user"
        let lastSuggested = side == "smtp" ? suggestedSMTPServer : suggestedIMAPServer
        if force || (mailboxText[serverKey] ?? "").isEmpty || mailboxText[serverKey] == lastSuggested {
            mailboxText[serverKey] = side == "smtp" ? suggestion.smtpServer : suggestion.imapServer
            mailboxText[securityKey] = side == "smtp" ? suggestion.smtpSecurity : suggestion.imapSecurity
            if side == "smtp" { suggestedSMTPServer = suggestion.smtpServer }
            else { suggestedIMAPServer = suggestion.imapServer }
        }
        mailboxText[userKey] = email
    }

    /// Prefill both sides from their picked addresses, as the CLI's
    /// configure does. Server fields, security and user only.
    private func applyMailSuggestion(provider: String) {
        applyMailboxSideSuggestion(side: "smtp", provider: provider, force: true)
        applyMailboxSideSuggestion(side: "imap", provider: provider, force: true)
    }

    /// Picking an address identifies the provider from its domain and
    /// suggests both sides' servers. Other waits for the typed address.
    private func handleMailboxAddressSelection(_ value: String) {
        mailboxText["mailbox_address"] = value
        mailboxText["mailbox_other_email"] = ""
        guard !MailServers.isOther(value) else { return }
        mailboxText["provider"] = MailServers.identifiedProvider(for: value)
        applyMailboxSideSuggestion(side: "smtp", provider: mailboxText["provider"] ?? "smtp", force: false)
        applyMailboxSideSuggestion(side: "imap", provider: mailboxText["provider"] ?? "smtp", force: false)
    }

    private func handleMailboxOtherEmailBlur() {
        guard MailServers.isOther(mailboxText["mailbox_address"] ?? ""),
              Plausible.email(resolvedMailboxAddress()) else { return }
        mailboxText["provider"] = MailServers.identifiedProvider(for: resolvedMailboxAddress())
        applyMailboxSideSuggestion(side: "smtp", provider: mailboxText["provider"] ?? "smtp", force: false)
        applyMailboxSideSuggestion(side: "imap", provider: mailboxText["provider"] ?? "smtp", force: false)
    }

    /// Live evaluation while typing the Other address: a plausible email
    /// identifies the provider and fills both sides' suggestions at once.
    private func handleMailboxTextChange(_ value: String) {
        guard MailServers.isOther(mailboxText["mailbox_address"] ?? ""), Plausible.email(value) else { return }
        mailboxText["provider"] = MailServers.identifiedProvider(for: value)
        applyMailboxSideSuggestion(side: "smtp", provider: mailboxText["provider"] ?? "smtp", force: false)
        applyMailboxSideSuggestion(side: "imap", provider: mailboxText["provider"] ?? "smtp", force: false)
    }

    private func mailboxControl(_ field: Field) -> some View {
        var textBinding = Binding(get: { mailboxText[field.id] ?? field.def },
                                  set: { value in
                                      mailboxText[field.id] = value
                                      if field.id == "smtp_password" || field.id == "imap_password" {
                                          let saveKey = field.id == "smtp_password" ? "save_smtp" : "save_imap"
                                          if value.isEmpty { mailboxToggles[saveKey] = false }
                                      }
                                      if field.id == "provider" {
                                          mailboxPage = 0
                                          applyMailSuggestion(provider: value)
                                      }
                                  })
        if field.id == "mailbox_address" {
            textBinding = Binding(get: { mailboxText[field.id] ?? field.def },
                                  set: { handleMailboxAddressSelection($0) })
        }
        return FieldControl(field: field,
                     textValue: textBinding,
                     toggleValue: Binding(get: { mailboxToggles[field.id] ?? field.defOn },
                                          set: { mailboxToggles[field.id] = $0 }),
                     labelAbove: true,
                     addressOptions: field.id == "mailbox_address"
                        ? MailServers.addressOptions(emails: summary?.emails ?? []) : nil,
                     onBlur: field.id == "mailbox_other_email" ? { handleMailboxOtherEmailBlur() } : nil,
                     onChange: field.id == "mailbox_other_email"
                        ? { handleMailboxTextChange($0) } : nil,
                     disabled: field.id == "save_smtp" && (mailboxText["smtp_password"] ?? "").isEmpty
                        || field.id == "save_imap" && (mailboxText["imap_password"] ?? "").isEmpty)
    }

    private func saveMailbox() {
        let values = mailboxValues
        if !records.facts.hasProfile && values.v("provider") != "clear" {
            mailboxRefusal = "Mailbox needs your details first: go back and save them before configuring mail."
            mailboxResult = ""
            return
        }
        mailboxRefusal = YouScreens.mailbox.check(values) ?? ""
        if !mailboxRefusal.isEmpty { mailboxResult = ""; return }
        mailboxResult = ""
        let built = YouScreens.mailbox.build(values, records.facts)
        let secrets = YouScreens.mailbox.fields.filter { $0.kind == .secret }
            .compactMap { mailboxText[$0.id] }.filter { !$0.isEmpty }
        Task {
            let result = await tool.run(built.argv, stdin: built.stdin, secrets: secrets)
            records.refresh()
            if result.ok {
                // The mailbox is optional: a successful clear counts too.
                // Advance to the next step; Done is re-checked from mail.json.
                selectedStep = stepIndex + 1 < WalkthroughStep.allCases.count
                    ? WalkthroughStep.allCases[stepIndex + 1] : nil
            } else {
                mailboxRefusal = "It stopped (exit \(result.status)) — its words are in the Log."
            }
        }
    }

    /// This page's own requirement before Next, validated on tap as a
    /// refusal notice — not as a live label. The last page is validated
    /// on save, by the screen's own check.
    private var profilePageProblem: String? {
        switch profilePage {
        case 0:
            if !(profileText["name"] ?? "").contains(where: { $0.isLetter }) {
                return "The tool needs a name for the letters."
            }
            if emailEntries.isEmpty { return "Give at least one email address." }
            return nil
        case 1:
            return nil  // the domains page is all optional
        case 2:
            return (profileText["country"] ?? "").isEmpty ? "Pick a country or territory." : nil
        default:
            return nil
        }
    }

    private func nextProfilePage() {
        guard profilePage + 1 < Self.profilePages.count else { saveProfile(); return }
        if let problem = profilePageProblem {
            profileRefusal = problem
            profileResult = ""
            return
        }
        profileRefusal = ""
        profilePage += 1
    }

    // MARK: Legal jurisdiction, mostly the mailing location

    private var jurisdictionPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Same as mailing location", isOn: Binding(
                get: { sameAsMailing },
                set: { newValue in
                    jurisdictionEdited = true
                    sameAsMailing = newValue
                    if !newValue && jurisdictionText.isEmpty {
                        jurisdictionText = ["country": profileText["country"] ?? "",
                                            "region": profileText["region"] ?? "",
                                            "city": profileText["city"] ?? ""]
                    }
                }))
            // The controls stay on screen either way — disabled, not hidden,
            // so nothing shifts when the toggle changes.
            VStack(alignment: .leading, spacing: 14) {
                ForEach(["country", "region", "city"], id: \.self) { id in
                    if let field = YouScreens.profile.fields.first(where: { $0.id == id }) {
                        jurisdictionControl(field)
                    }
                }
            }
            .disabled(sameAsMailing)
        }
    }

    /// The country the region label, help and list follow: the mailing one
    /// while the two are the same, the separate one otherwise.
    private var jurisdictionCountry: String {
        sameAsMailing ? (profileText["country"] ?? "") : (jurisdictionText["country"] ?? "")
    }

    private func jurisdictionBinding(_ field: Field) -> Binding<String> {
        Binding(
            get: { sameAsMailing ? (profileText[field.id] ?? field.def) : (jurisdictionText[field.id] ?? field.def) },
            set: { jurisdictionText[field.id] = $0; jurisdictionEdited = true })
    }

    private func jurisdictionControl(_ field: Field) -> some View {
        FieldControl(field: field,
                     textValue: jurisdictionBinding(field),
                     toggleValue: Binding(get: { false }, set: { _ in }),
                     labelAbove: true,
                     helpOverride: field.id == "region" ? RegionPrompt.help(for: jurisdictionCountry) : nil,
                     labelOverride: field.id == "region" ? RegionPrompt.label(for: jurisdictionCountry) : nil,
                     subdivisionOptions: field.id == "region" ? Subdivisions.options(for: jurisdictionCountry) : nil)
    }

    private func seedProfile() {
        if profileText.isEmpty {
            for field in YouScreens.profile.fields where field.kind != .toggle {
                profileText[field.id] = field.def
            }
            for field in YouScreens.profile.fields where field.kind == .toggle {
                profileToggles[field.id] = field.defOn
            }
            // Re-entering fills the saved profile, as the CLI's setup does
            // (its prompts show the saved answer as the default): only the
            // changed answers need typing again.
            if let summary, summary.hasProfile {
                profileText["name"] = summary.name
                profileText["alias_domain"] = summary.aliasDomain
                profileText["own_domain"] = summary.ownDomain
                aliasDomainEnabled = !summary.aliasDomain.isEmpty
                ownDomainEnabled = !summary.ownDomain.isEmpty
                savedAliasDomain = summary.aliasDomain
                savedOwnDomain = summary.ownDomain
                profileText["country"] = summary.country
                profileText["region"] = summary.region
                profileText["city"] = summary.city
                profileToggles["reply_only"] = summary.replyOnly
                emailEntries = summary.emails
                preservedPlace = summary.place
                if Places.jurisdictionKey(country: summary.country, region: summary.region) == summary.place {
                    sameAsMailing = true
                } else {
                    // The saved place came from a different jurisdiction
                    // than the mailing location: keep the mailing values
                    // on page 4 for editing, and preserve the saved place
                    // until the jurisdiction is actually changed.
                    sameAsMailing = false
                    jurisdictionText = ["country": summary.country, "region": summary.region,
                                        "city": summary.city]
                    jurisdictionEdited = false
                }
            }
        }
    }

    private func profileBinding(_ field: Field) -> Binding<String> {
        Binding(get: { profileText[field.id] ?? field.def }, set: { profileText[field.id] = $0 })
    }

    /// The shared email list (Form.swift): one entry, top address first.
    private var emailSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            EmailListControl(entries: $emailEntries, draft: $newEmail)
            Text("If your first address was made only for these requests, set that later on the Your details screen.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func profileControl(_ field: Field, helpOverride: String? = nil, disabled: Bool = false) -> some View {
        FieldControl(field: field,
                     textValue: profileBinding(field),
                     toggleValue: Binding(get: { profileToggles[field.id] ?? field.defOn },
                                          set: { profileToggles[field.id] = $0 }),
                     clearable: ["alias_domain", "own_domain", "city", "region", "country"].contains(field.id),
                     labelAbove: true, helpOverride: field.id == "region" ? RegionPrompt.help(for: profileText["country"] ?? "") : helpOverride,
                     labelOverride: field.id == "region" ? RegionPrompt.label(for: profileText["country"] ?? "") : nil,
                     subdivisionOptions: field.id == "region" ? Subdivisions.options(for: profileText["country"] ?? "") : nil,
                     disabled: disabled)
    }

    /// The two domain fields, each behind an enable checkbox: off disables
    /// the entry box, on lets it be typed. The CLI permits both at once
    /// (with different domains) — the checkboxes are independent, not a
    /// choice between them. Explaining what each does is the page's job.
    private var domainsPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Optional. Both can be used together, with different domains — they do opposite things: one changes where letters come from, the other widens what they ask for.")
                .font(.caption).foregroundStyle(.secondary)
            domainSection(
                title: "Use my own catch-all domain",
                isOn: $aliasDomainEnabled,
                explainer: "A domain you own that delivers any address at it to your mailbox. Each broker gets its own address there, e.g. spokeo@optout.example.com, so mail sold on names the broker; letters still find you by the addresses above.",
                field: YouScreens.profile.fields.first { $0.id == "alias_domain" }!)
            domainSection(
                title: "Ask for records under any address at a domain only I use",
                isOn: $ownDomainEnabled,
                explainer: "A domain only you use, such as example.com: letters also ask for records under any address at it, including variants like name+tag. Only enter a domain nobody else uses.",
                field: YouScreens.profile.fields.first { $0.id == "own_domain" }!)
        }
    }

    private func domainSection(title: String, isOn: Binding<Bool>, explainer: String, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(title, isOn: isOn)
            Text(explainer).font(.caption).foregroundStyle(.secondary)
            profileControl(field, disabled: !isOn.wrappedValue)
        }
    }

    /// What a disabled domain checkbox pipes: "-" clears a saved value,
    /// blank is a no-op when nothing is saved. nil means enabled — pipe
    /// what the box holds (blank keeps a saved value, "-" clears it).
    static func domainPipe(enabled: Bool, saved: String) -> String? {
        enabled ? nil : (saved.isEmpty ? "" : "-")
    }

    private func saveProfile() {
        // The list's top address is the first one; the rest join into the
        // comma-separated answer the tool asks for.
        if let first = emailEntries.first {
            profileText["email"] = first
            profileText["email2"] = emailEntries.dropFirst().joined(separator: ", ")
        }
        if let pipe = Self.domainPipe(enabled: aliasDomainEnabled, saved: savedAliasDomain) {
            profileText["alias_domain"] = pipe
        }
        if let pipe = Self.domainPipe(enabled: ownDomainEnabled, saved: savedOwnDomain) {
            profileText["own_domain"] = pipe
        }
        profileToggles["reply_only"] = false  // never asked during first-time setup
        // The place is derived from the jurisdiction page, not picked directly:
        // the mailing location when the two are the same, the separate
        // jurisdiction values otherwise.
        let computedPlace = Places.jurisdictionKey(
            country: sameAsMailing ? (profileText["country"] ?? "") : (jurisdictionText["country"] ?? ""),
            region: sameAsMailing ? (profileText["region"] ?? "") : (jurisdictionText["region"] ?? ""))
        profileText["place"] = (!sameAsMailing && !jurisdictionEdited && !preservedPlace.isEmpty
                                    && computedPlace != preservedPlace)
            ? preservedPlace : computedPlace
        let values = Values(text: profileText, toggles: profileToggles)
        profileRefusal = YouScreens.profile.check(values) ?? ""
        if !profileRefusal.isEmpty { profileResult = ""; return }
        profileResult = ""
        let built = YouScreens.profile.build(values, records.facts)
        Task {
            let result = await tool.run(built.argv, stdin: built.stdin)
            records.refresh()
            if result.ok, let summary = summary, WalkthroughStep.details.isDone(summary: summary, mail: mail) {
                // The list is not a step: download it now, with the profile
                // known, so regional places get their reviewed list. A
                // failure leaves the Dashboard's "No broker list yet"
                // widget as the retry; letters also fetch the list if empty.
                listAttempted = true
                if !summary.hasList {
                    _ = await tool.run(["brokers"])
                    records.refresh()
                }
                selectedStep = .mailbox
            } else if result.ok {
                profileResult = "Saved, but the location still needs a valid pick — choose one and try Next again."
            } else {
                profileRefusal = "It stopped (exit \(result.status)) — its words are in the Log."
            }
        }
    }

    private var completion: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 52, weight: .medium))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
            Text("You're set").font(.largeTitle.bold())
            Text("Every step is done or skipped. The Dashboard is your home from here — it shows what "
                + "needs attention and lets you run a round. You can reopen setup any time from Settings.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            Button("Open the Dashboard") {
                config.walkthroughDismissed = true
                config.showWalkthrough = false
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func advance() {
        let step = WalkthroughStep.allCases[stepIndex]
        if !(summary.map { step.isDone(summary: $0, mail: mail) } ?? false) {
            WalkthroughSkip.mark(step)
        }
        if stepIndex + 1 < WalkthroughStep.allCases.count {
            selectedStep = WalkthroughStep.allCases[stepIndex + 1]
        } else {
            selectedStep = nil
        }
    }
}
