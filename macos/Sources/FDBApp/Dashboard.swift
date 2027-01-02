// The dashboard action layer, as pure functions over raw facts only (GOALS, Dashboard): the widget stack,
// the all-quiet rule, and the quick-action eligibility. Nothing here re-derives CLI judgment; a widget
// navigates to a screen, it never computes what the tool would do.

import Foundation

struct DashboardWidget: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let destination: String  // a screen id, or "schedule"
    let systemImage: String

    /// The widgets that need the eye first: the one-time warning, held
    /// mail, overdue/refused work, dead addresses, and a schedule that
    /// cannot send. Presentation only — the condition is already raw.
    var isAttention: Bool {
        ["warning", "held", "chase", "bounced", "cant-send"].contains(id)
    }
}

/// One tile of the "At a glance" strip: a raw count, nothing derived.
struct OverviewStat: Identifiable, Equatable {
    let id: String
    let label: String
    let value: Int
    let systemImage: String
    let attention: Bool
}

enum DashboardModel {
    static let warningWords = "Some of these companies may not have you yet. This letter gives them your name and email."
    static let footer = "A sent letter is not a deletion. \"Done\" means the broker said so."

    static func widgets(summary: Summary, mail: MailFacts, scheduleInstalled: Bool,
                        schedule: ScheduleFacts?) -> [DashboardWidget] {
        var result: [DashboardWidget] = []
        if summary.warningNeeded && summary.firstLetterDrafts > 0 {
            result.append(DashboardWidget(id: "warning", title: "One-time warning",
                detail: warningWords + " Answer it once on the Write letters screen; first letters are held until then.",
                destination: "send", systemImage: "exclamationmark.triangle"))
        }
        if summary.heldCount > 0 {
            result.append(DashboardWidget(id: "held", title: "Held addresses",
                detail: "\(summary.heldCount) queued mail item(s) for brokers you have not seen yet. Look at each address before sending.",
                destination: "send", systemImage: "eye.slash"))
        }
        if summary.unreadNotices > 0 {
            result.append(DashboardWidget(id: "set-aside", title: "Set-aside replies",
                detail: "\(summary.unreadNotices) notice(s) kept for you when a scheduled run stopped partway.",
                destination: "inbox", systemImage: "envelope.badge"))
        }
        let chaseParts = [
            summary.overdue > 0 ? "\(summary.overdue) overdue" : "",
            summary.refusedCount > 0 ? "\(summary.refusedCount) refused twice" : "",
            summary.idWallCount > 0 ? "\(summary.idWallCount) at an ID wall" : "",
        ].filter { !$0.isEmpty }
        if !chaseParts.isEmpty {
            result.append(DashboardWidget(id: "chase", title: "Chase the late ones",
                detail: chaseParts.joined(separator: " · "), destination: "chase",
                systemImage: "clock.badge.exclamationmark"))
        }
        if summary.sendQueueCount > 0 {
            result.append(DashboardWidget(id: "send-queue", title: "Send queue",
                detail: "\(summary.sendQueueCount) email draft(s) and written answer(s) waiting to go.",
                destination: "send", systemImage: "paperplane"))
        }
        if summary.formsWaiting > 0 {
            result.append(DashboardWidget(id: "forms", title: "Forms waiting",
                detail: "\(summary.formsWaiting) form(s) ready for you to submit.",
                destination: "forms", systemImage: "doc.text"))
        }
        if summary.bouncedCount > 0 {
            result.append(DashboardWidget(id: "bounced", title: "Bounced addresses",
                detail: "\(summary.bouncedCount) address(es) did not exist. See the requests on one line.",
                destination: "list", systemImage: "arrow.uturn.left.circle"))
        }
        if !scheduleInstalled {
            result.append(DashboardWidget(id: "nothing-scheduled", title: "Nothing scheduled",
                detail: "No LaunchAgent is installed, so nothing runs on its own.",
                destination: "schedule", systemImage: "calendar.badge.exclamationmark"))
        }
        if mail.exists && !mail.remember && schedule?.send == true {
            result.append(DashboardWidget(id: "cant-send", title: "Can't send on schedule",
                detail: "The schedule sends, but mail.json does not remember the password (launchd carries no environment).",
                destination: "setup-mail", systemImage: "key.slash"))
        }
        if mail.exists, let schedule, scheduleInstalled, !schedule.inbox {
            result.append(DashboardWidget(id: "replies-not-checked", title: "Replies not checked",
                detail: "The schedule does not read the inbox.",
                destination: "schedule", systemImage: "tray"))
        }
        if !summary.hasList {
            result.append(DashboardWidget(id: "no-list", title: "No broker list yet",
                detail: summary.brokers == 0 ? "Download the list to start." : "Only hand-added brokers are on the list.",
                destination: "brokers-import", systemImage: "list.bullet.rectangle"))
        }
        return result
    }

    /// D6: all-quiet only when the widget stack is empty and a plist exists.
    static func isAllQuiet(widgets: [DashboardWidget], scheduleInstalled: Bool) -> Bool {
        widgets.isEmpty && scheduleInstalled
    }

    static func allQuietText(summary: Summary, schedule: ScheduleFacts?) -> String {
        let when: String
        if let daily = schedule?.dailyAt {
            when = "daily at \(daily)"
        } else if let every = schedule?.everyHours {
            when = "every \(every) hour(s)"
        } else {
            when = "on schedule"
        }
        return "All quiet — \(summary.waiting) requests sent and waiting. The Mac checks your mailbox \(when)."
    }

    /// Quick actions (D10): bare `auto` always; bare `inbox` only once mail.json exists.
    static func quickActions(mail: MailFacts) -> [(id: String, title: String, argv: [String])] {
        var actions = [(id: "auto", title: "Run a round now", argv: ["auto"])]
        if mail.exists {
            actions.append((id: "inbox", title: "Check inbox now", argv: ["inbox"]))
        }
        return actions
    }

    /// The "At a glance" strip: the counts a person scans first, in
    /// raw Summary terms. Overdue is the only attention tile — it is
    /// the one count that means work is already late.
    static func overviewStats(summary: Summary) -> [OverviewStat] {
        [
            OverviewStat(id: "waiting", label: "Waiting", value: summary.waiting,
                         systemImage: "tray", attention: false),
            OverviewStat(id: "overdue", label: "Overdue", value: summary.overdue,
                         systemImage: "clock.badge.exclamationmark", attention: summary.overdue > 0),
            OverviewStat(id: "drafts", label: "Drafts waiting", value: summary.sendQueueCount,
                         systemImage: "doc.text", attention: false),
            OverviewStat(id: "finished", label: "Finished", value: summary.finished,
                         systemImage: "checkmark.circle", attention: false),
            OverviewStat(id: "total", label: "Requests", value: summary.total,
                         systemImage: "list.number", attention: false),
        ]
    }

    /// Topline chips: by-phrase counts, zero omitted, sorted descending — plus the brokers count.
    static func toplineChips(summary: Summary) -> [(phrase: String, count: Int)] {
        summary.byPhrase.filter { $0.value > 0 }
            .sorted { $0.value > $1.value }
            .map { (phrase: $0.key, count: $0.value) }
    }
}
