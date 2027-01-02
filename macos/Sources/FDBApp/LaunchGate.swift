// What the first window shows on launch, out of ContentView: the
// first-run splash, the walkthrough, or the main window — and whether
// the broker list should download itself. Pure decisions over raw
// facts only (D5); the view renders whichever destination this picks.

import Foundation

enum LaunchGate {
    enum Destination: Equatable {
        case splash
        case walkthrough
        case main
    }

    static func destination(showWalkthrough: Bool, walkthroughDismissed: Bool,
                            introSeen: Bool, load: RecordsLoad,
                            mail: MailFacts, skipped: Set<String>,
                            reviewed: Bool = false) -> Destination {
        // The CLI plays its first-run agent only when there is no
        // state.json yet; mirror that with the introSeen stamp, so the
        // splash precedes the walkthrough exactly once per install.
        if !introSeen, case .notSetYet = load { return .splash }
        if showWalkthrough { return .walkthrough }
        if walkthroughDismissed { return .main }
        switch load {
        case .notSetYet:
            return .walkthrough
        case .loaded(let summary):
            // The walkthrough ends when every step is Done or Skipped —
            // not when the first one saves.
            return Walkthrough.isComplete(summary: summary, mail: mail, skipped: skipped,
                                          reviewed: reviewed)
                ? .main : .walkthrough
        case .unreadable:
            return .main
        }
    }

    /// The broker list downloads itself once per appearance when a
    /// profile exists but no list does — the same rule in the main
    /// window and on wizard re-entry.
    static func shouldDownloadList(load: RecordsLoad, attempted: Bool, busy: Bool) -> Bool {
        guard !attempted, !busy, case .loaded(let summary) = load else { return false }
        return summary.hasProfile && summary.placeValid && !summary.hasList
    }
}
