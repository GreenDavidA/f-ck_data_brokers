// The first-run walkthrough: a checklist in the CLI Get-started order — details, first
// letters, send — with Mailbox optional in between. The broker list is not a step:
// it is downloaded automatically once the details are saved (and on startup when a
// profile exists but no list does), so the user never has to ask for it. Done is
// raw state.json / mail.json truth only (D5); a skipped step is stamped in
// app-side UserDefaults, never in the tool's records, and state.json truth always
// wins over a skip. Having a LaunchAgent plist is not a gate.

import Foundation

enum WalkthroughStep: CaseIterable, Identifiable {
    case details, mailbox, letters, send

    var id: String {
        switch self {
        case .details: return "details"
        case .mailbox: return "mailbox"
        case .letters: return "letters"
        case .send: return "send"
        }
    }

    var title: String {
        switch self {
        case .details: return "Your details"
        case .mailbox: return "Mailbox (optional)"
        case .letters: return "Write first set of letters"
        case .send: return "Send first set of letters"
        }
    }

    var blurb: String {
        switch self {
        case .details: return "Your legal name, email address and where you live. Letters are written with these details. The broker list downloads itself once these are saved."
        case .mailbox: return "Connect the mailbox letters leave from and replies are read from."
        case .letters: return "Write removal letters as drafts for the brokers on your list."
        case .send: return "Send the drafts that are waiting."
        }
    }

    /// What opening the step actually asks for, in plain words — grounded in the screen behind it.
    var detail: String {
        switch self {
        case .details: return "Enter your name, email address, town and region, and pick the location your request covers. Saved on this Mac only."
        case .mailbox: return "Enter the SMTP and IMAP servers for your provider and an app password. Saving passwords in the system password manager lets scheduled runs sign in."
        case .letters: return "Pick how many letters to write, and narrow them by kind, name or registry. Review them before sending anything."
        case .send: return "Sends up to 20 letters from your mailbox, only to brokers on your list."
        }
    }

    /// The primary button's verb, matching what the screen behind it does.
    var actionTitle: String {
        switch self {
        case .details: return "Enter your details"
        case .mailbox: return "Set up the mailbox"
        case .letters: return "Write first set of letters"
        case .send: return "Send first set of letters"
        }
    }

    var destination: String {
        switch self {
        case .details: return "setup-profile"
        case .mailbox: return "setup-mail"
        case .letters: return "letters"
        case .send: return "send"
        }
    }

    var optional: Bool { self == .mailbox }

    func isDone(summary: Summary, mail: MailFacts) -> Bool {
        switch self {
        case .details: return summary.hasProfile && summary.placeValid
        case .mailbox: return mail.exists
        // Drafts written, or already sent: once the first set is sent the
        // drafts count drops to zero, and the step must stay Done.
        case .letters: return summary.drafts > 0 || summary.formsWaiting > 0 || summary.sentCount > 0
        case .send: return summary.sentCount > 0
        }
    }
}

enum Walkthrough {
    static func isComplete(summary: Summary, mail: MailFacts, skipped: Set<String>) -> Bool {
        WalkthroughStep.allCases.allSatisfy { $0.isDone(summary: summary, mail: mail) || skipped.contains($0.id) }
    }

    /// The step Continue should resume at: the first one not actually
    /// Done. Skipped steps are unfinished work too — a skip stamp ends
    /// the wizard, it does not finish the step.
    static func firstUnfinished(summary: Summary, mail: MailFacts) -> WalkthroughStep? {
        WalkthroughStep.allCases.first { !$0.isDone(summary: summary, mail: mail) }
    }

    /// A setup has started once any step is Done or Skipped.
    static func setupStarted(summary: Summary?, mail: MailFacts, skipped: Set<String>) -> Bool {
        WalkthroughStep.allCases.contains { step in
            (summary.map { step.isDone(summary: $0, mail: mail) } ?? false)
                || skipped.contains(step.id)
        }
    }

    /// A step's status word for the wizard's step list: Done from raw
    /// facts, Skipped from the app-side stamp, then current or not.
    static func status(of step: WalkthroughStep, summary: Summary?, mail: MailFacts,
                       skipped: Set<String>, isCurrent: Bool) -> String {
        if let summary, step.isDone(summary: summary, mail: mail) { return "Done" }
        if skipped.contains(step.id) { return "Skipped" }
        return isCurrent ? "In Progress" : "Not done"
    }

    static func statusIcon(_ status: String) -> String {
        switch status {
        case "Done": return "checkmark.circle.fill"
        case "Skipped": return "arrow.forward.circle"
        case "In Progress": return "circle.fill"
        default: return "circle"
        }
    }

    /// How many steps count as finished: Done and Skipped only — an
    /// "In Progress" step is not-yet-done work, not a completion.
    static func completedCount(summary: Summary?, mail: MailFacts, skipped: Set<String>,
                               selected: WalkthroughStep?) -> Int {
        WalkthroughStep.allCases.filter {
            ["Done", "Skipped"].contains(status(of: $0, summary: summary, mail: mail,
                                                skipped: skipped, isCurrent: $0 == selected))
        }.count
    }
}

enum WalkthroughSkip {
    private static let key = "fdb.walkthrough.skipped"

    static var skipped: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: key) }
    }

    static func mark(_ step: WalkthroughStep) {
        var current = skipped
        current.insert(step.id)
        skipped = current
    }

    static func clearAll() { skipped = [] }
}
