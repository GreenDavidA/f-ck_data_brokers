// A run that found something worth knowing says so outside the window: new
// replies, a refusal, a stopped run. The CLI has no --json for the app to
// read, so notifications come from the records themselves: the Summary
// before the run against the Summary after it, raw counts only.

import UserNotifications

@MainActor
enum Notify {
    static func askPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// What changed between two record snapshots, as (title, body) pairs
    /// worth a notification. Pure counting over raw facts — no CLI
    /// judgment is re-derived here.
    nonisolated static func changes(before: Summary, after: Summary) -> [(title: String, body: String)] {
        var result: [(title: String, body: String)] = []
        let sent = after.sentCount - before.sentCount
        let refused = after.refusedCount - before.refusedCount
        if sent > 0 || refused > 0 {
            result.append((sent > 0 && refused > 0
                ? "\(sent) letters sent, \(refused) refused"
                : (sent > 0 ? "\(sent) letters sent" : "\(refused) refused"),
                "Open the app to see what the server said."))
        }
        let replies = after.answerMailCount - before.answerMailCount
        if replies > 0 {
            result.append(("\(replies) new broker \(replies == 1 ? "reply" : "replies")",
                           "Open the app to read what they said and answer."))
        }
        if after.unreadNotices > before.unreadNotices {
            result.append(("A run needs you", "Open the app to see what stopped."))
        }
        return result
    }

    /// After a run: refresh first, then compare. A failed run says why
    /// in its first error line, as before.
    static func fromRun(before: Summary?, after: Summary?, result: ToolResult) {
        if !result.ok {
            let firstLine = result.err.split(separator: "\n").first.map(String.init) ?? "it said why in its words"
            post(title: "A run stopped", body: String(firstLine.prefix(160)))
            return
        }
        guard let before, let after else { return }
        for change in changes(before: before, after: after) {
            post(title: change.title, body: change.body)
        }
    }
}
