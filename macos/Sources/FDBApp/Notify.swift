// A run that found something worth knowing says so outside the window: new replies, a refusal, a stopped schedule.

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

    /// What a --json result of auto or inbox means to the person: the counts worth a sound and a word.
    static func fromRoutines(_ result: ToolResult, tool: Tool) {
        guard let json = result.json else {
            if !result.ok {
                let firstLine = result.err.split(separator: "\n").first.map(String.init) ?? "it said why in its words"
                post(title: "A run stopped", body: String(firstLine.prefix(160)))
            }
            return
        }
        if let replies = json["replies"] as? [[String: Any]], !replies.isEmpty {
            post(title: "\(replies.count) new broker \(replies.count == 1 ? "reply" : "replies")", body: "Open the app to read what they said and answer.")
        }
        if let notes = json["notes"] as? [String] {
            for note in notes where note.contains("was not read") || note.contains("Nothing was sent") {
                post(title: "A scheduled run needs you", body: String(note.prefix(160)))
                break
            }
        }
        if let sent = json["sent"] as? [String], let refused = json["refused"] as? [[String: Any]], !refused.isEmpty {
            tool.say("Notification: \(sent.count) sent, \(refused.count) refused.")
            post(title: "\(sent.count) letters sent, \(refused.count) refused", body: "Open the app to see what the server said.")
        }
    }
}
