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
        case .details: return "Who the brokers remove, and where you live. Needed for everything after."
        case .list: return "Download the public broker list. Hand-added brokers alone do not count."
        case .mailbox: return "Needed for automated sending and reading replies. Optional — skip it and send by hand for now."
        case .letters: return "Write the first drafts. Done when a draft or form sheet exists."
        case .send: return "Send what is waiting. Done when a request has gone out."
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
