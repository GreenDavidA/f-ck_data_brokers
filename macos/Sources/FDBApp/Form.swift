// One screen per command, drawn from a few field kinds. Each screen is curated by hand from the CLI's own
// command table and its prompt order: the fields, their defaults and the piped answers are chosen so the tool
// sees exactly what a person would type at a terminal. The tool reads piped input with plain input(), so an
// answer on a line is an answer — including for password prompts, which the app never echoes to the Log.

import SwiftUI

struct Field: Identifiable, Sendable {
    enum Kind: Equatable, Sendable { case text, secret, area, number, toggle, choice([String]) }
    let id: String
    let label: String
    let kind: Kind
    var placeholder = ""
    var help = ""
    var def = ""
    var defOn = false
    /// Shown as a `*` on the label, so required-ness is visible before
    /// anyone tries to submit — the SwiftUI form convention.
    var required = false
    /// For choice fields whose values are machine keys: what the user reads
    /// instead of the key. The piped value stays the key.
    var choiceLabels: [String: String] = [:]
}

struct Values: Sendable {
    var text: [String: String] = [:]
    var toggles: [String: Bool] = [:]
    func v(_ key: String) -> String { (text[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    func on(_ key: String) -> Bool { toggles[key] ?? false }
}

struct Run: Sendable {
    let argv: [String]
    var stdin: String? = nil

    /// The answers to a command's prompts, one per line. An empty answer is a line of its own: it accepts the
    /// tool's default, which is how "leave this as it is" is said at a terminal.
    static func lines(_ answers: [String]) -> String? {
        answers.isEmpty ? nil : answers.map { $0 + "\n" }.joined()
    }
}

/// What the app knows from state.json that changes which prompts a command will ask.
struct Facts: Equatable, Sendable {
    var hasProfile = false
    var warningNeeded = false
}

struct Screen: Identifiable, Sendable {
    let id: String
    let title: String
    let blurb: String
    let fields: [Field]
    let build: @Sendable (Values, Facts) -> Run
    /// Says why not to run, when the answer would only be rejected by the tool after some typing.
    var check: @Sendable (Values) -> String? = { _ in nil }
    /// Let the before/after record diff post a notification.
    var notifies = false
    /// Refuse to run before a profile exists (D11: Mailbox). A `provider` value of "clear" is exempt,
    /// as the CLI allows `setup --mail clear` without a profile.
    var requiresProfile = false
}

struct NavSubgroup: Identifiable, Sendable {
    let id: String
    let name: String  // empty: render flat under the group
    let screens: [Screen]
}

struct NavGroup: Identifiable, Sendable {
    let id: String
    let name: String
    let systemImage: String
    let subgroups: [NavSubgroup]
}

enum Plausible {
    static func email(_ value: String) -> Bool {
        value.contains("@") && value.contains(".") && !value.hasPrefix("@") && !value.hasSuffix("@")
    }
}

/// Seeding a form from its screen's own defaults: text fields take
/// their `def`, toggles their `defOn`. The same fill in the sidebar
/// screens and the walkthrough's inline forms.
enum FormSeed {
    static func defaults(for fields: [Field]) -> (text: [String: String], toggles: [String: Bool]) {
        var text: [String: String] = [:]
        var toggles: [String: Bool] = [:]
        for field in fields where field.kind != .toggle { text[field.id] = field.def }
        for field in fields where field.kind == .toggle { toggles[field.id] = field.defOn }
        return (text, toggles)
    }

    /// The answers a run pipes, drawn from the current text/toggles with
    /// the field defaults for anything untouched.
    static func values(for fields: [Field], text: [String: String], toggles: [String: Bool]) -> Values {
        var values = Values(text: [:], toggles: [:])
        for field in fields {
            values.text[field.id] = text[field.id] ?? field.def
            values.toggles[field.id] = toggles[field.id] ?? field.defOn
        }
        return values
    }
}

/// The two gates a Run goes through before the screen's own check: the
/// first-time letters warning (a dialog, not a field) and the profile
/// requirement (D11). Both renderings ask the same questions.
enum ScreenRunGate {
    static func asksWarning(screenID: String, facts: Facts, warningToggle: Bool) -> Bool {
        screenID == "letters" && facts.warningNeeded && !warningToggle
    }

    /// A screen that requires a profile refuses before a profile exists,
    /// unless the answer is "clear" — as the CLI allows `setup --mail
    /// clear` without a profile.
    static func blocksForMissingProfile(screen: Screen, facts: Facts, values: Values) -> Bool {
        screen.requiresProfile && !facts.hasProfile && values.v("provider") != "clear"
    }
}

/// The closed set of company kinds (kinds.TYPES): what a company does
/// with people's data. A "type" filter is a pick from this list, never
/// free text — the CLI refuses a word that is not a type. The piped
/// value stays the key; the dropdown shows the key with what it means.
enum BrokerKinds {
    static let options: [String] = ["", "people-search", "public-records", "marketing", "advertising",
                                    "location", "work-contacts", "risk", "health", "platform",
                                    "phone-company", "other", "unsorted"]
    static let labels: [String: String] = [
        "people-search": "people-search — look people up by name, phone number or address",
        "public-records": "public-records — publish court, arrest or property records",
        "marketing": "marketing — sell consumer lists, leads or audiences for mail, email and phone marketing",
        "advertising": "advertising — online advertising and measurement, mostly by cookie or device",
        "location": "location — sell where phones and people go",
        "work-contacts": "work-contacts — sell the contact details of people at work",
        "risk": "risk — identity checks, fraud, credit, background and debt tracing",
        "health": "health — sell data about patients, health or care professionals",
        "platform": "platform — social media, shops and big tech you may have an account with",
        "phone-company": "phone-company — phone carriers",
        "other": "other — sell data in another way",
        "unsorted": "unsorted — not settled from the company's own pages yet",
    ]
    static let help = "A kind is what a company does with people's data (for example, people-search: look people up by name, phone or address). Picking one writes only to companies of that kind; blank writes to every kind. The limit applies within the kind picked."

    /// The pickable kinds, without the blank "all kinds" entry.
    static var kindKeys: [String] { Array(options.dropFirst()) }

    /// What a kind means, from its display label after the key.
    static func description(for key: String) -> String {
        guard let label = labels[key], let dash = label.range(of: " — ") else { return "" }
        return String(label[dash.upperBound...])
    }

    /// A friendly header for the key, which stays internal. Documented
    /// exception: the CLI has no display names of its own, only the key
    /// and what it means, so the header is app-invented — the key with
    /// hyphens as spaces and a capital first letter. The description
    /// underneath stays verbatim from kinds.TYPES (pinned by
    /// tests/test_macos_kinds.py); only the header is ours.
    static func header(for key: String) -> String {
        let words = key.replacingOccurrences(of: "-", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

/// The region field's label and help, once the country is known: the one
/// word for that country (UK needs "County or local area" — a county is not
/// every UK area; Australia needs "State or territory" for the same reason).
/// No value is checked.
enum RegionPrompt {
    private static func key(for country: String) -> String {
        country.lowercased().replacingOccurrences(of: ".", with: "")
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func label(for country: String) -> String {
        switch key(for: country) {
        case "uk", "gb", "gbr", "united kingdom", "great britain", "england",
             "scotland", "wales", "northern ireland",
             "united kingdom of great britain and northern ireland":
            return "County or local area"
        case "us", "usa", "united states", "united states of america":
            return "State"
        case "au", "aus", "australia":
            return "State or territory"
        case "ca", "can", "canada":
            return "Province"
        case "jp", "jpn", "japan", "日本":
            return "Prefecture"
        default:
            return "Region"
        }
    }

    /// The help under the region field, specific to the country picked.
    static func help(for country: String) -> String {
        switch key(for: country) {
        case "us", "usa", "united states", "united states of america":
            return "Pick your state; it narrows local coverage for US places."
        case "ca", "can", "canada":
            return "Pick your province; it narrows local coverage for Canadian places."
        case "jp", "jpn", "japan", "日本":
            return "Pick your prefecture, as you use it."
        case "au", "aus", "australia":
            return "Pick your state or territory, as you use it."
        case "uk", "gb", "gbr", "united kingdom", "great britain", "england",
             "scotland", "wales", "northern ireland",
             "united kingdom of great britain and northern ireland":
            return "Your county or local area, as you use it."
        default:
            return "Free text, as you use it."
        }
    }
}

/// One email entry, one list, shared by the walkthrough and the Your details
/// screen: the top address is the primary one (letters sent from it, brokers
/// reply there); the rest are the addresses brokers may hold. The list is a
/// native bordered, selectable List: drag a row, or select it and use the
/// toolbar's Move Up / Move Down, to reorder; Remove (or Delete) takes a row out.
struct EmailListControl: View {
    @Binding var entries: [String]
    @Binding var draft: String
    @State private var refusal = ""
    @State private var selection: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Email addresses *").font(.callout)
            HStack(spacing: 8) {
                TextField("", text: $draft, prompt: Text("e.g. avery@example.com"))
                    .onSubmit { add() }
                Button("Add") { add() }
            }
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { index, address in
                        HStack(spacing: 8) {
                            Text(address).font(.callout)
                            if index == 0 {
                                Text("Primary")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.secondary.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        .tag(address)
                    }
                    .onMove(perform: move)
                }
                .listStyle(.bordered(alternatesRowBackgrounds: true))
                .frame(height: listHeight)
                toolbar
            }
            .focusable()
            .onKeyPress(.delete) {
                removeSelected()
                return .handled
            }
            if !refusal.isEmpty {
                Notice(kind: .warning, text: refusal).font(.caption)
            }
            Text("The first address is where letters are sent from and brokers reply. Add each address once; drag a row, or select it and use Move Up or Move Down, to make one first. At least one address is required.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var listHeight: CGFloat {
        entries.isEmpty ? 36 : min(196, CGFloat(entries.count) * 28 + 8)
    }

    private var selectedIndex: Int? {
        selection.flatMap { entries.firstIndex(of: $0) }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Button { moveSelected(by: -1) } label: {
                Label("Move Up", systemImage: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(selectedIndex.map { $0 == 0 } ?? true)
            Button { moveSelected(by: 1) } label: {
                Label("Move Down", systemImage: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(selectedIndex.map { $0 == entries.count - 1 } ?? true)
            Button { removeSelected() } label: {
                Label("Remove", systemImage: "minus")
            }
            .buttonStyle(.borderless)
            .disabled(selection == nil)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(NSColor.controlBackgroundColor))
        .overlay(alignment: .top) {
            Rectangle().fill(Color(NSColor.separatorColor)).frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(NSColor.separatorColor)).frame(height: 1)
        }
    }

    private func add() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        guard Plausible.email(value), !entries.contains(value) else {
            refusal = "That does not look like a new email address, different from the ones listed."
            return
        }
        refusal = ""
        entries.append(value)
        draft = ""
    }

    private func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        entries.move(fromOffsets: source, toOffset: destination)
    }

    private func moveSelected(by delta: Int) {
        guard let index = selectedIndex else { return }
        let target = index + delta
        guard entries.indices.contains(target) else { return }
        entries.swapAt(index, target)
    }

    private func removeSelected() {
        guard let index = selectedIndex else { return }
        entries.remove(at: index)
        selection = nil
    }
}

/// One field, rendered once: the walkthrough's profile pages and ScreenView
/// both use this. `labelAbove` puts the label over the control (the
/// walkthrough's plain VStack); otherwise the control carries the label as
/// its title (Form's grouped style). `clearable` adds the Clear button that
/// sends "-" itself, for the profile screen's saved values.
struct FieldControl: View {
    let field: Field
    @Binding var textValue: String
    @Binding var toggleValue: Bool
    var clearable = false
    var labelAbove = false
    var helpOverride: String? = nil
    var labelOverride: String? = nil
    /// When set, a text field becomes a picker over these values (plus a
    /// blank choice): the region field, for US and Canada only.
    var subdivisionOptions: [String]? = nil
    /// When set, a text field becomes an address picker over these values
    /// (the entered addresses, then Other): the mailbox sending/reading
    /// address fields. The sentinel value renders as "Other".
    var addressOptions: [String]? = nil
    /// Called when a text field loses focus — the mailbox "Other" address
    /// fields evaluate their server suggestion then.
    var onBlur: (() -> Void)? = nil
    /// Called with each new value as a text field is edited — the mailbox
    /// "Other" address fields evaluate their server suggestion live, so
    /// the fill never depends on focus-loss timing alone.
    var onChange: ((String) -> Void)? = nil
    /// A toggle rendered disabled — the mailbox Save-password checkboxes
    /// stay off until their password field holds something.
    var disabled = false

    @FocusState private var focused: Bool

    private var displayLabel: String {
        if let labelOverride { return labelOverride }
        return field.required ? field.label + " *" : field.label
    }

    var body: some View {
        if labelAbove {
            VStack(alignment: .leading, spacing: 4) {
                Text(displayLabel).font(.callout)
                control
                helpText
            }
        } else {
            control
            helpText
        }
    }

    @ViewBuilder
    private var control: some View {
        switch field.kind {
        case .text:
            if let addressOptions {
                Picker(labelAbove ? "" : displayLabel, selection: $textValue) {
                    ForEach(addressOptions, id: \.self) { option in
                        Text(MailServers.isOther(option) ? "Other" : option).tag(option)
                    }
                }
                .accessibilityLabel(displayLabel)
                .accessibilityIdentifier("field.\(field.id)")
                .onAppear {
                    if textValue.isEmpty {
                        textValue = addressOptions.first ?? MailServers.otherSentinel
                    }
                }
            } else if let subdivisionOptions {
                // No blank choice in a closed-set dropdown: the first entry
                // is the default, and picking another country resets it.
                Picker(labelAbove ? "" : displayLabel, selection: $textValue) {
                    ForEach(subdivisionOptions, id: \.self) { option in
                        Text(option).tag(option)
                    }
                }
                .accessibilityLabel(displayLabel)
                .accessibilityIdentifier("field.\(field.id)")
                .onAppear {
                    if !subdivisionOptions.contains(textValue) {
                        textValue = subdivisionOptions.first ?? ""
                    }
                }
                .onChange(of: subdivisionOptions) {
                    if !subdivisionOptions.contains(textValue) {
                        textValue = subdivisionOptions.first ?? ""
                    }
                }
            } else if clearable {
                HStack {
                    TextField(labelAbove ? "" : displayLabel, text: $textValue, prompt: Text(field.placeholder))
                        .accessibilityLabel(displayLabel)
                        .accessibilityIdentifier("field.\(field.id)")
                    Button("Clear") { textValue = "-" }
                        .accessibilityIdentifier("field.\(field.id).clear")
                }
            } else {
                TextField(labelAbove ? "" : displayLabel, text: textBinding(), prompt: Text(field.placeholder))
                    .accessibilityLabel(displayLabel)
                    .accessibilityIdentifier("field.\(field.id)")
                    .focused($focused)
                    .onChange(of: focused) { if !focused { onBlur?() } }
            }
        case .secret:
            SecureField(labelAbove ? "" : displayLabel, text: $textValue, prompt: Text(field.placeholder))
                .accessibilityLabel(displayLabel)
                .accessibilityIdentifier("field.\(field.id)")
        case .area:
            VStack(alignment: .leading, spacing: 4) {
                if !labelAbove { Text(displayLabel).font(.callout) }
                TextEditor(text: $textValue).font(.system(.body, design: .monospaced)).frame(height: 120)
                    .accessibilityIdentifier("field.\(field.id)")
            }
        case .number:
            TextField(labelAbove ? "" : displayLabel, text: $textValue, prompt: Text(field.placeholder))
                .accessibilityIdentifier("field.\(field.id)")
        case .toggle:
            Toggle(labelAbove ? "" : displayLabel, isOn: $toggleValue)
                .accessibilityIdentifier("field.\(field.id)")
                .disabled(disabled)
        case .choice(let options):
            Picker(labelAbove ? "" : displayLabel, selection: $textValue) {
                ForEach(options, id: \.self) { option in
                    Text(option.isEmpty ? "(leave blank)" : (field.choiceLabels[option] ?? option)).tag(option)
                }
            }
            .accessibilityIdentifier("field.\(field.id)")
        }
    }

    /// The text binding, reporting edits to `onChange` when one is set
    /// (the mailbox "Other" fields evaluate live while typing).
    private func textBinding() -> Binding<String> {
        guard let onChange else { return $textValue }
        return Binding(get: { textValue },
                       set: { newValue in
                           textValue = newValue
                           onChange(newValue)
                       })
    }

    @ViewBuilder
    private var helpText: some View {
        if let helpOverride {
            Text(helpOverride).font(.caption).foregroundStyle(.secondary)
        } else if !field.help.isEmpty {
            Text(field.help).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// The "How many letters" stepper's range, shared by the Write letters
/// and Send screens: the count is picked with up/down buttons, never
/// typed, so it always stays inside 1...20.
enum LetterLimit {
    static let range = 1...20

    /// The value to show and pipe for whatever text the binding holds:
    /// unparseable text falls back to the field's default of 20, and
    /// anything outside the range clamps to it.
    static func clamped(_ text: String) -> Int {
        min(max(Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 20,
                range.lowerBound), range.upperBound)
    }
}

/// "How many letters" as an up/down spinner (1–20), bound to the same
/// text value the screen's build pipes as --limit.
struct LetterLimitControl: View {
    let label: String
    @Binding var value: String

    private var intValue: Binding<Int> {
        Binding(get: { LetterLimit.clamped(value) },
                set: { value = String($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.callout)
            Stepper(value: intValue, in: LetterLimit.range) {
                Text("\(intValue.wrappedValue) letters")
            }
            .accessibilityLabel(label)
            .accessibilityIdentifier("letter-limit")
            .onAppear { value = String(LetterLimit.clamped(value)) }
        }
    }
}

struct ScreenView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    let screen: Screen
    var navigate: ((String) -> Void)? = nil
    @State private var text: [String: String] = [:]
    @State private var toggles: [String: Bool] = [:]
    @State private var emailEntries: [String] = []
    @State private var emailDraft = ""
    @State private var lastRun = ""
    @State private var lastOK = false
    @State private var refusal = ""
    /// The one-time warning is a confirmation dialog, not a field: the
    /// hidden warning toggle is set only from its "Write anyway" button.
    @State private var showWarningConfirm = false
    /// The last server each side was auto-suggested, so a later address
    /// change can tell a suggested server from one the user edited.
    @State private var suggestedSMTPServer = ""
    @State private var suggestedIMAPServer = ""
    /// The Write letters screen is paged (LettersPageView); this is the
    /// current page, reset on seed.
    @State private var lettersPage = 0
    /// The in-app review of the drafts `letters` just wrote (SendPageView).
    @State private var showSendPage = false

    private var currentPlace: String {
        if case .loaded(let summary) = records.load { return summary.place }
        return ""
    }

    private var lettersPages: [LettersPage] { LettersPages.pages(place: currentPlace) }
    private var lettersPageClamped: LettersPage {
        lettersPages[min(lettersPage, lettersPages.count - 1)]
    }

    private func lettersNext() {
        if let problem = LettersValidation.nextRefusal(page: lettersPageClamped, text: text, toggles: toggles) {
            refusal = problem
            return
        }
        refusal = ""
        lettersPage += 1
    }

    var body: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: ScreenIcon.forID(screen.id))
                        .font(.title2).foregroundStyle(.tint)
                        .frame(width: 32, height: 32)
                    Text(screen.blurb).font(.callout).foregroundStyle(.secondary)
                }
                if screen.id == "send" && records.facts.warningNeeded {
                    // D2: the warning is a banner only — no confirmation, no extra field. First letters
                    // are held until the warning is answered once on the Write letters screen; follow-ups still go.
                    Notice(kind: .warning, text: "Some of these companies may not have you yet. This letter gives them your name and email. "
                        + "New first letters will be held until you answer this once on the Write letters screen; follow-ups still go.")
                }
            }
            Section("Your answers") {
                if screen.id == "setup-profile" {
                    // The email list replaces the email/email2 boxes; the rest
                    // of the fields render as usual.
                    ForEach(screen.fields.filter { $0.id == "name" }) { field in control(field) }
                    EmailListControl(entries: $emailEntries, draft: $emailDraft)
                    ForEach(screen.fields.filter { ["reply_only", "alias_domain", "own_domain", "country", "city", "region", "place"].contains($0.id) }) { field in
                        control(field)
                    }
                } else if screen.id == "letters" {
                    // Paged: how many and which kind, then the filters, then
                    // the phone page for Hong Kong and Taiwan only. The
                    // warning is asked as a confirmation dialog on Run,
                    // never as a field — see showWarningConfirm.
                    LettersPageView(screen: screen, text: $text, toggles: $toggles,
                                    place: currentPlace, page: lettersPageClamped)
                } else if screen.id == "setup-mail" {
                    // Only the fields the chosen provider asks for: see
                    // YouScreens.visibleFields, shared with the walkthrough.
                    ForEach(YouScreens.visibleFields(screen.fields,
                                                     provider: text["provider"] ?? "smtp",
                                                     toggles: toggles, text: text)) { field in control(field) }
                } else {
                    ForEach(screen.fields) { field in control(field) }
                }
            }
            Section {
                if !refusal.isEmpty { Notice(kind: .warning, text: refusal) }
                if screen.id == "letters" {
                    HStack {
                        Button("Back") { lettersPage -= 1 }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("screen.back")
                            .disabled(lettersPage == 0 || tool.busy)
                        Spacer()
                        if lettersPage + 1 < lettersPages.count {
                            Button("Next") { lettersNext() }
                                .buttonStyle(.borderedProminent)
                                .accessibilityIdentifier("screen.next")
                                .disabled(tool.busy)
                        } else {
                            Button { run() } label: {
                                Label("Run", systemImage: "play.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("screen.run")
                            .disabled(tool.busy)
                            .keyboardShortcut(.defaultAction)
                        }
                        if tool.busy { ProgressView().controlSize(.small) }
                    }
                } else {
                    HStack {
                        Button { run() } label: {
                            Label("Run", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("screen.run")
                        .disabled(tool.busy)
                        .keyboardShortcut(.defaultAction)
                        if tool.busy { ProgressView().controlSize(.small) }
                        Spacer()
                    }
                }
                if !lastRun.isEmpty {
                    Notice(kind: lastOK ? .success : .error, text: lastRun)
                    if screen.id == "letters" && lastOK {
                        // The CLI's review step: the drafts are written,
                        // not sent — look at them before running Send.
                        // In the sidebar this goes to the Review drafts
                        // pane; the sheet stays for the walkthrough.
                        Button("Review drafts") {
                            if let navigate { navigate("review") } else { showSendPage = true }
                        }
                    }
                    if navigate != nil {
                        Button("Show in Log") { navigate?("log") }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(screen.title)
        .sheet(isPresented: $showSendPage) {
            SendPageView(fileURL: URL(fileURLWithPath: records.config.sendPageFile))
        }
        .onAppear(perform: seed)
        .onChange(of: text["provider"]) { applyMailSuggestion() }
        .confirmationDialog("Write to them anyway?", isPresented: $showWarningConfirm) {
            Button("Write anyway", role: .destructive) {
                toggles["warning"] = true
                run()
            }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("Some companies may not have you yet. This letter gives them your name and email. "
                + "Writing anyway records this once — it will not be asked again.")
        }
    }

    private func seed() {
        if text.isEmpty {
            lettersPage = 0
            let defaults = FormSeed.defaults(for: screen.fields)
            text = defaults.text
            toggles = defaults.toggles
            var savedMailboxApplied = false
            if screen.id == "setup-mail", case .loaded(let summary) = records.load {
                if let first = summary.emails.first {
                    text["mailbox_address"] = first
                    text["provider"] = MailServers.identifiedProvider(for: first)
                }
                if let saved = SavedMailSettings.load(fromPath: records.config.mailFile),
                   saved.email.caseInsensitiveCompare(summary.email) == .orderedSame {
                    applySavedMailbox(saved, emails: summary.emails)
                    savedMailboxApplied = true
                }
            }
            // Re-running setup shows the saved answers as defaults, as the
            // CLI's prompts do; blank still keeps them.
            if screen.id == "setup-profile", case .loaded(let summary) = records.load, summary.hasProfile {
                text["name"] = summary.name
                text["alias_domain"] = summary.aliasDomain
                text["own_domain"] = summary.ownDomain
                text["country"] = summary.country
                text["city"] = summary.city
                text["region"] = summary.region
                text["place"] = summary.place
                toggles["reply_only"] = summary.replyOnly
                emailEntries = summary.emails
            }
            if !savedMailboxApplied { applyMailSuggestion() }
        }
    }

    /// Restore the saved mailbox, as the CLI's setup --mail shows its
    /// answers as defaults. Passwords stay blank: they live in the
    /// Keychain, never in mail.json.
    private func applySavedMailbox(_ saved: SavedMailSettings, emails: [String]) {
        text["provider"] = saved.provider
        text["ca"] = saved.ca
        text["oauth_id"] = saved.clientID
        text["tenant"] = saved.tenant
        toggles["remember"] = saved.remember
        toggles["save_smtp"] = saved.remember
        toggles["save_imap"] = saved.remember
        if emails.contains(saved.email) {
            text["mailbox_address"] = saved.email
        } else {
            text["mailbox_address"] = MailServers.otherSentinel
            text["mailbox_other_email"] = saved.email
        }
        applySavedSide(side: "smtp", server: saved.smtpServer, security: saved.smtpSecurity, user: saved.smtpUser)
        applySavedSide(side: "imap", server: saved.imapServer, security: saved.imapSecurity, user: saved.imapUser)
    }

    private func applySavedSide(side: String, server: String, security: String, user: String) {
        text[side + "_server"] = server
        text[side + "_security"] = security
        text[side + "_user"] = user
        if side == "smtp" { suggestedSMTPServer = server } else { suggestedIMAPServer = server }
    }

    /// The mailbox address currently resolved: the picked address, or the
    /// typed one when Other is picked. Empty means no suggestion yet.
    private func resolvedAddress() -> String {
        MailboxPages.resolvedAddress(mailboxAddress: text["mailbox_address"] ?? "",
                                     otherEmail: text["mailbox_other_email"] ?? "")
    }

    /// Fill one side from its address, as the CLI's configure does: known
    /// domains get their hosts, Bridge its local ones, unknown domains
    /// nothing. User always follows the address; server/security follow
    /// only when forced (seed, provider change) or the current server is
    /// still the last suggestion — a hand-edited server stays as-is.
    private func applySideSuggestion(side: String, force: Bool) {
        let serverKey = side + "_server", securityKey = side + "_security", userKey = side + "_user"
        let lastSuggested = side == "smtp" ? suggestedSMTPServer : suggestedIMAPServer
        guard let fill = MailboxPages.fill(side: side, provider: text["provider"] ?? "smtp",
                                          email: resolvedAddress(),
                                          currentServer: text[serverKey] ?? "",
                                          currentSecurity: text[securityKey] ?? "",
                                          currentUser: text[userKey] ?? "",
                                          lastSuggested: lastSuggested, force: force) else { return }
        text[serverKey] = fill.server
        text[securityKey] = fill.security
        text[userKey] = fill.user
        if side == "smtp" { suggestedSMTPServer = fill.lastSuggested }
        else { suggestedIMAPServer = fill.lastSuggested }
    }

    /// Prefill both sides from their picked addresses, as the CLI's
    /// configure does. Server fields, security and user only — never
    /// passwords or the CA file.
    private func applyMailSuggestion() {
        guard screen.id == "setup-mail" else { return }
        applySideSuggestion(side: "smtp", force: true)
        applySideSuggestion(side: "imap", force: true)
    }

    /// Picking an address identifies the provider from its domain and
    /// suggests both sides' servers. Other waits for the typed address.
    private func handleAddressSelection(_ value: String) {
        text["mailbox_address"] = value
        text["mailbox_other_email"] = ""
        guard !MailServers.isOther(value) else { return }
        text["provider"] = MailServers.identifiedProvider(for: value)
        applySideSuggestion(side: "smtp", force: false)
        applySideSuggestion(side: "imap", force: false)
    }

    private func handleOtherEmailBlur() {
        guard MailServers.isOther(text["mailbox_address"] ?? ""),
              Plausible.email(resolvedAddress()) else { return }
        text["provider"] = MailServers.identifiedProvider(for: resolvedAddress())
        applySideSuggestion(side: "smtp", force: false)
        applySideSuggestion(side: "imap", force: false)
    }

    /// Live evaluation while typing the Other address: a plausible email
    /// identifies the provider and fills both sides' suggestions at once.
    private func handleTextChange(_ value: String) {
        guard screen.id == "setup-mail",
              MailServers.isOther(text["mailbox_address"] ?? ""), Plausible.email(value) else { return }
        text["provider"] = MailServers.identifiedProvider(for: value)
        applySideSuggestion(side: "smtp", force: false)
        applySideSuggestion(side: "imap", force: false)
    }

    private var profileEmails: [String] {
        if case .loaded(let summary) = records.load { return summary.emails }
        return []
    }

    private func binding(_ field: Field) -> Binding<String> {
        Binding(get: { text[field.id] ?? field.def }, set: { text[field.id] = $0 })
    }

    /// The text binding for a field, with the mailbox address and
    /// save-password behaviours the plain binding does not have.
    private func addressBinding(for field: Field) -> Binding<String> {
        var result = binding(field)
        if field.id == "smtp_password" || field.id == "imap_password" {
            let saveKey = field.id == "smtp_password" ? "save_smtp" : "save_imap"
            result = Binding(get: { text[field.id] ?? field.def },
                             set: { newValue in
                                 text[field.id] = newValue
                                 if newValue.isEmpty { toggles[saveKey] = false }
                             })
        }
        if field.id == "mailbox_address" {
            result = Binding(get: { text[field.id] ?? field.def },
                             set: { handleAddressSelection($0) })
        }
        return result
    }

    private func control(_ field: Field) -> some View {
        controlView(field, addressBinding(for: field))
    }

    @ViewBuilder
    private func controlView(_ field: Field, _ addressBinding: Binding<String>) -> some View {
        // The Send screen's "How many letters" is the shared 1–20
        // stepper, as on the Write letters page — not a typed number.
        if screen.id == "send" && field.id == "limit" {
            LetterLimitControl(label: field.label, value: binding(field))
        } else {
            FieldControl(field: field,
                     textValue: addressBinding,
                     toggleValue: Binding(get: { toggles[field.id] ?? field.defOn },
                                          set: { toggles[field.id] = $0 }),
                     clearable: screen.id == "setup-profile"
                        && ["email2", "alias_domain", "own_domain", "city", "region"].contains(field.id),
                     helpOverride: field.id == "region" ? RegionPrompt.help(for: text["country"] ?? "") : nil,
                     labelOverride: field.id == "region" ? RegionPrompt.label(for: text["country"] ?? "") : nil,
                     subdivisionOptions: field.id == "region" ? Subdivisions.options(for: text["country"] ?? "") : nil,
                     addressOptions: field.id == "mailbox_address"
                        ? MailServers.addressOptions(emails: profileEmails) : nil,
                     onBlur: field.id == "mailbox_other_email" ? { handleOtherEmailBlur() } : nil,
                     onChange: field.id == "mailbox_other_email"
                        ? { handleTextChange($0) } : nil,
                     disabled: field.id == "save_smtp" && (text["smtp_password"] ?? "").isEmpty
                        || field.id == "save_imap" && (text["imap_password"] ?? "").isEmpty)
        }
    }

    private func run() {
        // First-time warning: ask as a yes/no dialog before anything runs.
        // "Write anyway" sets the warning toggle and re-enters here; "Not
        // yet" runs nothing, as answering n at the CLI writes nothing.
        if ScreenRunGate.asksWarning(screenID: screen.id, facts: records.facts,
                                     warningToggle: toggles["warning"] ?? false) {
            showWarningConfirm = true
            return
        }
        if screen.id == "setup-profile", let answers = ProfilePages.emailAnswers(from: emailEntries) {
            text["email"] = answers.email
            text["email2"] = answers.email2
        }
        let values = FormSeed.values(for: screen.fields, text: text, toggles: toggles)
        if ScreenRunGate.blocksForMissingProfile(screen: screen, facts: records.facts, values: values) {
            refusal = "Mailbox needs your details first: run \"Your details\" (setup) before configuring mail. "
                + "The tool will not ask for mail settings without a profile."
            return
        }
        refusal = screen.check(values) ?? ""
        if !refusal.isEmpty { return }
        let built = screen.build(values, records.facts)
        let secrets = screen.fields.filter { $0.kind == .secret }
            .compactMap { text[$0.id] }.filter { !$0.isEmpty }
        lastRun = "Running: " + built.argv.joined(separator: " ")
        lastOK = false
        let before = currentSummary
        Task {
            let result = await tool.run(built.argv, stdin: built.stdin, secrets: secrets)
            lastOK = result.ok
            lastRun = result.ok ? "Done — its words are in the Log." : "It stopped (exit \(result.status)) — its words are in the Log."
            records.refresh()
            if screen.notifies { Notify.fromRun(before: before, after: currentSummary, result: result) }
        }
    }

    private var currentSummary: Summary? {
        if case .loaded(let summary) = records.load { return summary }
        return nil
    }
}
