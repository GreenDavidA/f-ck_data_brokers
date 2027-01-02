// Where the tool's records live, as this app reads them. state.json is the tool's own file, decoded defensively:
// an upstream change that renames a field must degrade to "cannot read", never to a crash or a wrong number.
// The summary below mirrors the CLI's own counting (tracker.status, tracker.waiting_for_reply,
// records.forms_waiting, tracker.request_states) from raw fields only. One documented limitation: the CLI's
// regions.allowed judgment is not re-derived here, so a request outside current regional coverage can count
// here where the terminal would not show it. The Status screen keeps that judgment.

import Foundation
import Combine

struct FDBState: Decodable {
    struct Profile: Decodable {
        let name: String?
        let email: String?
        let email2: String?
        let city: String?
        let region: String?
        let country: String?
        let place: String?
        let alias_domain: String?
        let own_domain: String?
        let reply_only: Bool?
    }

    struct Request: Decodable {
        let ref: String?
        let broker: String?
        let state: String?
        let sent_at: Double?
        let due_at: Double?
        let regional_batch: Bool?
        let via: String?
        let subject: String?
        let body: String?
    }

    struct Broker: Decodable {
        let name: String?
        let email: String?
        let unseen: Bool?
        let left_out: Bool?
    }

    struct MailItem: Decodable {
        let ref: String?
        let label: String?
        let subject: String?
        let body: String?
    }

    let profile: Profile?
    let requests: [String: Request]?
    let brokers: [String: Broker]?
    let mail: [MailItem]?
    let to_read: [String]?
    let business: Bool?
    let registered: Bool?
    let avoid_apps: Bool?
    let skip: [String]?
    let letters_warning_accepted: Bool?
    let simplelogin: Bool?
}

struct Summary: Equatable {
    var name = ""
    var email = ""
    /// Every address in the profile, first (top) address first, then the
    /// comma-separated others — person.own_emails, read-only.
    var emails: [String] = []
    var city = ""
    var region = ""
    var country = ""
    var place = ""
    var aliasDomain = ""
    var ownDomain = ""
    var replyOnly = false
    var total = 0
    var byPhrase: [String: Int] = [:]  // tracker.request_states words, sorted in the view
    var drafts = 0        // email drafts: state draft, via != form (records.unsent's first-letter shape)
    var formsWaiting = 0  // records.forms_waiting: form_waiting, minus skip and left_out
    var waiting = 0       // tracker.waiting_for_reply
    var overdue = 0       // waiting_for_reply past due_at, minus skip and left_out (D3)
    var finished = 0      // done, no_record, and suppressed that settles (via form or a tel- broker)
    var troubled = 0      // refused, bounced
    var refusedCount = 0
    var bouncedCount = 0
    var idWallCount = 0
    var mailWaiting = 0   // every queued mail item
    var answerMailCount = 0  // mail whose label starts "answer-"
    var heldCount = 0     // queued mail joining an unseen broker (D9)
    var sentCount = 0     // requests with sent_at > 0
    var unreadNotices = 0 // kept for you when a scheduled run stopped partway
    var brokers = 0
    var hasProfile = false
    var placeValid = false
    var hasList = false   // brokers loaded and not all "me-" hand-adds
    var business = false
    var registered = false
    var avoidApps = false
    // The same test the tool makes before it asks the letters warning: nobody has answered it, and no letter
    // outside a one-time regional batch has gone out yet (sent_at > 0: a draft carries 0).
    var warningNeeded = false
    var firstLetterDrafts: Int { drafts }
    var sendQueueCount: Int { drafts + answerMailCount }
}

enum StateSummary {
    /// tracker.opt_out_settles: a form request, or a letter to your own phone company.
    static func optOutSettles(via: String?, brokerKey: String?) -> Bool {
        via == "form" || (brokerKey?.hasPrefix("tel-") ?? false)
    }

    /// tracker.waiting_for_reply.
    static func waitingForReply(state: String?, via: String?, brokerKey: String?) -> Bool {
        switch state {
        case "sent", "acknowledged", "answered":
            return true
        case "suppressed":
            return !optOutSettles(via: via, brokerKey: brokerKey)
        default:
            return false
        }
    }

    /// records.form_waiting.
    static func formWaiting(state: String?, via: String?) -> Bool {
        state == "form" || (state == "draft" && via == "form")
    }

    static let stateWords: [String: String] = [
        "id_wall": "their only form demands ID",
        "form": "they want their form filled in",
        "draft": "letter written, not sent",
        "sent": "sent, waiting",
        "acknowledged": "they said \"received\"",
        "answered": "you answered their excuse",
        "answer_waiting": "answer written, not sent",
        "refused": "refused twice",
        "bounced": "their address is dead",
        "done": "they say deleted",
        "no_record": "they hold nothing",
        "suppressed": "opted out, deletion unconfirmed",
        "form_blocked": "on hold, no email follow-up",
        "form_followup": "form follow-up written, not sent",
    ]

    /// tracker.request_states, minus the regions.allowed overlay (CLI judgment, documented limitation).
    static func phrase(state: String?, via: String?, brokerKey: String?,
                       brokerLeftOut: Bool, answerQueued: Bool) -> String {
        let key = state ?? "?"
        if brokerLeftOut && !["done", "no_record", "suppressed", "bounced"].contains(key) {
            return "off the list, no further requests"
        }
        if key == "draft" && formWaiting(state: key, via: via) {
            return "form sheet written, not submitted"
        }
        if key == "answered" && answerQueued {
            return stateWords["answer_waiting"]!
        }
        if key == "suppressed" && (brokerKey?.hasPrefix("tel-") ?? false) {
            return "they say opted out"
        }
        return stateWords[key] ?? key
    }

    static func summarize(_ state: FDBState) -> Summary {
        var summary = Summary()
        if let profile = state.profile {
            summary.name = profile.name ?? ""
            summary.email = profile.email ?? ""
            summary.city = profile.city ?? ""
            summary.region = profile.region ?? ""
            summary.country = profile.country ?? ""
            summary.place = profile.place ?? ""
            summary.aliasDomain = profile.alias_domain ?? ""
            summary.ownDomain = profile.own_domain ?? ""
            summary.replyOnly = profile.reply_only ?? false
            var seen = Set<String>()
            for address in [profile.email ?? ""] + (profile.email2 ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } {
                if !address.isEmpty, seen.insert(address).inserted { summary.emails.append(address) }
            }
        }
        summary.placeValid = Places.isValid(summary.place)
        summary.brokers = state.brokers?.count ?? 0
        summary.hasList = summary.brokers > 0 && !(state.brokers ?? [:]).keys.allSatisfy { $0.hasPrefix("me-") }
        summary.mailWaiting = state.mail?.count ?? 0
        summary.unreadNotices = state.to_read?.count ?? 0
        summary.hasProfile = !(state.profile?.name ?? "").isEmpty
        summary.business = state.business ?? false
        summary.registered = state.registered ?? false
        summary.avoidApps = state.avoid_apps ?? false
        let skipped = Set(state.skip ?? [])
        let brokers = state.brokers ?? [:]
        let requests = state.requests ?? [:]
        var sentBefore = false
        for request in requests.values {
            if let sentAt = request.sent_at, sentAt > 0, request.regional_batch != true { sentBefore = true }
        }
        summary.warningNeeded = !(state.letters_warning_accepted ?? false) && !sentBefore
        let answerRefs = Set((state.mail ?? []).filter { ($0.label ?? "").hasPrefix("answer-") }.compactMap(\.ref))
        let now = Date().timeIntervalSince1970
        for request in requests.values {
            summary.total += 1
            let key = request.state ?? "?"
            let brokerKey = request.broker ?? ""
            let broker = brokers[brokerKey]
            let leftOut = broker?.left_out ?? false
            summary.byPhrase[phrase(state: key, via: request.via, brokerKey: brokerKey,
                                    brokerLeftOut: leftOut, answerQueued: answerRefs.contains(request.ref ?? "")),
                             default: 0] += 1
            if let sentAt = request.sent_at, sentAt > 0 { summary.sentCount += 1 }
            if waitingForReply(state: key, via: request.via, brokerKey: brokerKey) {
                summary.waiting += 1
                if let due = request.due_at, due > 0, due < now, !skipped.contains(brokerKey), !leftOut {
                    summary.overdue += 1
                }
            }
            if key == "draft" && request.via != "form" { summary.drafts += 1 }
            if formWaiting(state: key, via: request.via), !skipped.contains(brokerKey), !leftOut {
                summary.formsWaiting += 1
            }
            switch key {
            case "done", "no_record":
                summary.finished += 1
            case "suppressed":
                if optOutSettles(via: request.via, brokerKey: brokerKey) { summary.finished += 1 }
            case "refused":
                summary.troubled += 1
                summary.refusedCount += 1
            case "bounced":
                summary.troubled += 1
                summary.bouncedCount += 1
            case "id_wall":
                summary.idWallCount += 1
            default:
                break
            }
        }
        summary.answerMailCount = (state.mail ?? []).filter { ($0.label ?? "").hasPrefix("answer-") }.count
        summary.heldCount = (state.mail ?? []).filter { item in
            guard let request = requests[item.ref ?? ""] else { return false }
            return brokers[request.broker ?? ""]?.unseen == true
        }.count
        return summary
    }
}

enum RecordsLoad: Equatable {
    case notSetYet          // no FDB_HOME configured and no default folder yet
    case unreadable(String) // the file is there but this app cannot make sense of it
    case loaded(Summary)
}

/// How state.json is read off disk. The default reads the file itself;
/// tests inject a loader returning canned loads, so `Records` can be
/// driven without touching the real records folder.
typealias StateFileLoading = (String) -> RecordsLoad

enum StateFileLoader {
    static func load(fromPath path: String) -> RecordsLoad {
        guard FileManager.default.isReadableFile(atPath: path) else {
            return FileManager.default.fileExists(atPath: path)
                ? .unreadable("state.json is there but could not be read.") : .notSetYet
        }
        guard let data = FileManager.default.contents(atPath: path),
              let state = try? JSONDecoder().decode(FDBState.self, from: data) else {
            return .unreadable("state.json could not be decoded. It may belong to another version of the tool.")
        }
        return .loaded(StateSummary.summarize(state))
    }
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
    private let loader: StateFileLoading
    private var timer: Timer?

    init(config: Config, loader: @escaping StateFileLoading = StateFileLoader.load, poll: Bool = true) {
        self.config = config
        self.loader = loader
        refresh()
        if poll {
            timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
    }

    func refresh() {
        let loaded = loader(config.stateFile)
        if case .loaded = loaded { lastRead = Date() }
        load = loaded
    }
}
