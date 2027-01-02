// The sidebar, in the CLI menu's own page names and journey order (GOALS, Navigation): Get started,
// Manage requests, More tools (with subgroups), then This Mac (Schedule and Log, handled in Views).
// Every screen keeps a home — demotions relocate, never remove. Catalog.screens stays the flat list
// the contract and mapping tests walk.

import Foundation

/// One SF Symbol per screen, so the sidebar and each screen's header identify a command by sight
/// instead of repeating the same group icon down every row.
enum ScreenIcon {
    static func forID(_ id: String) -> String {
        switch id {
        case "setup-profile": return "person.text.rectangle"
        case "setup-mail": return "envelope"
        case "setup-simplelogin": return "at"
        case "setup-language": return "globe"
        case "business": return "briefcase"
        case "registered": return "building.columns"
        case "password": return "key"
        case "update": return "arrow.down.circle"
        case "brokers-import": return "arrow.down.doc"
        case "add": return "plus.circle"
        case "find": return "magnifyingglass"
        case "types": return "list.bullet"
        case "fix": return "wrench"
        case "apps": return "app.badge"
        case "telecom": return "antenna.radiowaves.left.and.right"
        case "skip": return "forward"
        case "letters": return "doc.text"
        case "review": return "eye"
        case "forms": return "doc.richtext"
        case "optout-all": return "paperplane.circle"
        case "optout": return "doc"
        case "sent": return "checkmark.circle"
        case "control": return "slider.horizontal.3"
        case "chase": return "bell.badge"
        case "send": return "paperplane"
        case "auto": return "play.circle"
        case "inbox": return "tray.full"
        case "reply": return "arrowshape.turn.up.left"
        case "noid": return "shield"
        case "formproblem": return "exclamationmark.bubble"
        case "checkform": return "checklist"
        case "teach": return "graduationcap"
        case "share": return "square.and.arrow.up"
        case "list": return "list.number"
        case "status": return "gauge"
        case "more": return "sparkles"
        default: return "doc"
        }
    }
}

enum Catalog {
    static let groups: [NavGroup] = [getStarted, manageRequests, moreTools]

    static var screens: [Screen] { groups.flatMap { $0.subgroups.flatMap(\.screens) } }

    static let getStarted = NavGroup(id: "get-started", name: "Get started", systemImage: "star",
        subgroups: [NavSubgroup(id: "get-started", name: "", screens: [
            YouScreens.profile, YouScreens.mailbox, BrokerScreens.importList, LetterScreens.letters,
            LetterScreens.send, LetterScreens.recordSent, LetterScreens.optoutAll])])

    static let manageRequests = NavGroup(id: "manage-requests", name: "Manage requests", systemImage: "tray.full",
        subgroups: [NavSubgroup(id: "manage-requests", name: "", screens: [
            ReplyScreens.inbox, ReplyScreens.reply, LetterScreens.forms, LetterScreens.chase,
            ReplyScreens.formproblem, ReplyScreens.checkform, ReplyScreens.noid, LetterScreens.auto])])

    static let moreTools = NavGroup(id: "more-tools", name: "More tools", systemImage: "wrench.and.screwdriver",
        subgroups: [
            NavSubgroup(id: "your-setup", name: "Your setup", screens: [
                YouScreens.simplelogin, YouScreens.language, YouScreens.business, YouScreens.registered,
                YouScreens.leakCheck, YouScreens.update]),
            NavSubgroup(id: "broker-tools", name: "Broker tools", screens: [
                BrokerScreens.add, BrokerScreens.find, BrokerScreens.types, BrokerScreens.fix, BrokerScreens.skip,
                BrokerScreens.telecom, BrokerScreens.apps, LetterScreens.control]),
            NavSubgroup(id: "letter-helpers", name: "Letter helpers", screens: [
                LetterScreens.blankOptout]),
            NavSubgroup(id: "see-share", name: "See & share", screens: [
                SeeScreens.status, ReplyScreens.teach, ReplyScreens.share, SeeScreens.list, SeeScreens.more]),
        ])
}
