// The sidebar, in the CLI menu's own page names and journey order (GOALS, Navigation): Get started,
// Manage requests, More tools (with subgroups), then This Mac (Schedule and Log, handled in Views).
// Every screen keeps a home — demotions relocate, never remove. Catalog.screens stays the flat list
// the contract and mapping tests walk.

import Foundation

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
