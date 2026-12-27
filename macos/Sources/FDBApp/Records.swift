// Where the tool's records live, as this app reads them. state.json is the tool's own file, decoded defensively:
// an upstream change that renames a field must degrade to "cannot read", never to a crash or a wrong number.

import Foundation
import Combine

struct FDBState: Decodable {
    struct Profile: Decodable {
        let name: String?
        let email: String?
        let plus_tag: Bool?
        let place: String?
    }

    struct Request: Decodable {
        let ref: String?
        let broker: String?
        let state: String?
        let sent_at: Double?
        let due_at: Double?
        let regional_batch: Bool?
    }

    struct Broker: Decodable {
        let name: String?
        let email: String?
    }

    struct MailItem: Decodable {
        let ref: String?
        let label: String?
    }

    let profile: Profile?
    let requests: [String: Request]?
    let brokers: [String: Broker]?
    let mail: [MailItem]?
    let to_read: [String]?
    let business: Bool?
    let registered: Bool?
    let letters_warning_accepted: Bool?
}

struct Summary {
    var name = ""
    var email = ""
    var plusTag = false
    var place = ""
    var total = 0
    var byState: [String: Int] = [:]
    var drafts = 0        // written, not sent
    var waiting = 0       // sent, no word yet
    var overdue = 0       // their days are up
    var finished = 0      // done, no_record, suppressed
    var troubled = 0      // refused, bounced
    var mailWaiting = 0   // answers, reminders and notices queued
    var unreadNotices = 0 // kept for you when a scheduled run stopped partway
    var brokers = 0
    var hasProfile = false
    // The same test the tool makes before it asks the letters warning: nobody has answered it, and no letter
    // outside a one-time regional batch has gone out yet.
    var warningNeeded = false
}

enum RecordsLoad {
    case notSetYet          // no FDB_HOME configured and no default folder yet
    case unreadable(String) // the file is there but this app cannot make sense of it
    case loaded(Summary)
}

@MainActor
final class Records: ObservableObject {
    @Published private(set) var load: RecordsLoad = .notSetYet
    @Published private(set) var lastRead = Date.distantPast

    /// What the app knows from the records that changes which prompts a command will ask.
    var facts: Facts {
        if case .loaded(let summary) = load {
            return Facts(hasProfile: summary.hasProfile, warningNeeded: summary.warningNeeded)
        }
        return Facts()
    }

    let config: Config
    private var timer: Timer?

    init(config: Config) {
        self.config = config
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        let path = config.stateFile
        guard FileManager.default.isReadableFile(atPath: path) else {
            load = FileManager.default.fileExists(atPath: path) ? .unreadable("state.json is there but could not be read.") : .notSetYet
            return
        }
        guard let data = FileManager.default.contents(atPath: path),
              let state = try? JSONDecoder().decode(FDBState.self, from: data) else {
            load = .unreadable("state.json could not be decoded. It may belong to another version of the tool.")
            return
        }
        lastRead = Date()
        load = .loaded(summarize(state))
    }

    private func summarize(_ state: FDBState) -> Summary {
        var summary = Summary()
        if let profile = state.profile {
            summary.name = profile.name ?? ""
            summary.email = profile.email ?? ""
            summary.plusTag = profile.plus_tag == true
            summary.place = profile.place ?? ""
        }
        summary.brokers = state.brokers?.count ?? 0
        summary.mailWaiting = state.mail?.count ?? 0
        summary.unreadNotices = state.to_read?.count ?? 0
        summary.hasProfile = !(state.profile?.name ?? "").isEmpty
        var sentBefore = false
        for request in (state.requests ?? [:]).values {
            if request.sent_at != nil && request.regional_batch != true { sentBefore = true }
        }
        summary.warningNeeded = !(state.letters_warning_accepted ?? false) && !sentBefore
        let now = Date().timeIntervalSince1970
        for request in (state.requests ?? [:]).values {
            summary.total += 1
            let key = request.state ?? "?"
            summary.byState[key, default: 0] += 1
            switch key {
            case "draft", "form", "form_blocked", "form_followup":
                summary.drafts += 1
            case "sent", "acknowledged", "answered":
                summary.waiting += 1
            case "done", "no_record", "suppressed":
                summary.finished += 1
            case "refused", "bounced":
                summary.troubled += 1
            default:
                break
            }
            if (key == "sent" || key == "acknowledged"), let due = request.due_at, due > 0, due < now {
                summary.overdue += 1
            }
        }
        return summary
    }
}
