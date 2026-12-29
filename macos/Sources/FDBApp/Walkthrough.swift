// The first-run walkthrough: a checklist in the CLI Get-started order — details, broker list, first
// letters, send — with Mailbox optional in between. Done is raw state.json / mail.json truth only (D5);
// a skipped step is stamped in app-side UserDefaults, never in the tool's records, and state.json truth
// always wins over a skip. Having a LaunchAgent plist is not a gate.

import Foundation

enum WalkthroughStep: CaseIterable, Identifiable {
    case details, list, mailbox, letters, send

    var id: String {
        switch self {
        case .details: return "details"
        case .list: return "list"
        case .mailbox: return "mailbox"
        case .letters: return "letters"
        case .send: return "send"
        }
    }

    var title: String {
        switch self {
        case .details: return "Your details"
        case .list: return "Download the list"
        case .mailbox: return "Mailbox (optional)"
        case .letters: return "First letters"
        case .send: return "Send what is waiting"
        }
    }

    var blurb: String {
        switch self {
        case .details: return "Your name, email and where you live. Everything else builds on this."
        case .list: return "Bring in the public list of data brokers, so there is something to write to."
        case .mailbox: return "Let the app send letters and read replies for you. Optional — you can send by hand instead."
        case .letters: return "Write the first removal letters. They wait for your review before anything goes out."
        case .send: return "Send what is waiting, once you have read it."
        }
    }

    /// What opening the step shows, in plain words — the wizard's promise before the form appears.
    var detail: String {
        switch self {
        case .details: return "A short form. Your details stay on this Mac."
        case .list: return "One tap downloads the list. Nothing is sent anywhere."
        case .mailbox: return "Your mail servers and an app password. The password can be remembered in the Keychain."
        case .letters: return "The letters are written as drafts first. Read them before they go."
        case .send: return "Only what you have reviewed is sent, and only to the brokers on your list."
        }
    }

    var destination: String {
        switch self {
        case .details: return "setup-profile"
        case .list: return "brokers-import"
        case .mailbox: return "setup-mail"
        case .letters: return "letters"
        case .send: return "send"
        }
    }

    var optional: Bool { self == .mailbox }

    func isDone(summary: Summary, mail: MailFacts) -> Bool {
        switch self {
        case .details: return summary.hasProfile && summary.placeValid
        case .list: return summary.hasList
        case .mailbox: return mail.exists
        case .letters: return summary.drafts > 0 || summary.formsWaiting > 0
        case .send: return summary.sentCount > 0
        }
    }
}

enum Walkthrough {
    static func isComplete(summary: Summary, mail: MailFacts, skipped: Set<String>) -> Bool {
        WalkthroughStep.allCases.allSatisfy { $0.isDone(summary: summary, mail: mail) || skipped.contains($0.id) }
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
