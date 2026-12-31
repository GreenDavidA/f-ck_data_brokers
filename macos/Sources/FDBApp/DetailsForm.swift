// The "Your details" wizard's decisions, out of the view: which pages the
// details entry has, what Next refuses on each, how the two domain
// checkboxes pipe, how the email list becomes answers, and which place a
// save derives. Pure Foundation — the view renders, this decides.

import Foundation

enum ProfilePages {
    struct Page {
        let title: String
        let ids: [String]
    }

    /// Four short pages, so each fits the pane with its labels visible:
    /// identity, then the optional domains, then the mailing address,
    /// then the legal jurisdiction.
    static let all: [Page] = [
        Page(title: "Name and email", ids: ["name", "email", "email2", "reply_only"]),
        Page(title: "Your domains (optional)", ids: ["alias_domain", "own_domain"]),
        Page(title: "Mailing location", ids: ["country", "region", "city"]),
        Page(title: "Legal jurisdiction location", ids: ["country", "region", "city"]),
    ]

    static func page(at index: Int) -> Page {
        all[min(max(index, 0), all.count - 1)]
    }

    static func pageLabel(at index: Int) -> String {
        "page \(min(max(index, 0), all.count - 1) + 1) of \(all.count)"
    }

    /// This page's own requirement before Next, validated on tap as a
    /// refusal notice — not as a live label. The last page is validated
    /// on save, by the screen's own check.
    static func problem(page: Int, text: [String: String], emailEntries: [String]) -> String? {
        switch page {
        case 0:
            if !(text["name"] ?? "").contains(where: { $0.isLetter }) {
                return "The tool needs a name for the letters."
            }
            if emailEntries.isEmpty { return "Give at least one email address." }
            return nil
        case 1:
            return nil  // the domains page is all optional
        case 2:
            return (text["country"] ?? "").isEmpty ? "Pick a country or territory." : nil
        default:
            return nil
        }
    }

    /// What a disabled domain checkbox pipes: "-" clears a saved value,
    /// blank is a no-op when nothing is saved. nil means enabled — pipe
    /// what the box holds (blank keeps a saved value, "-" clears it).
    static func domainPipe(enabled: Bool, saved: String) -> String? {
        enabled ? nil : (saved.isEmpty ? "" : "-")
    }

    /// The email list as the two answers the tool asks for: the top
    /// address is the first one; the rest join into the comma-separated
    /// answer. nil when the list is empty.
    static func emailAnswers(from entries: [String]) -> (email: String, email2: String)? {
        guard let first = entries.first else { return nil }
        return (first, entries.dropFirst().joined(separator: ", "))
    }

    /// The place a save derives: the mailing location when the two are
    /// the same, the separate jurisdiction values otherwise — unless the
    /// jurisdiction was never edited and the saved place still differs,
    /// in which case the saved place is preserved.
    static func place(mailingCountry: String, mailingRegion: String,
                      jurisdictionCountry: String, jurisdictionRegion: String,
                      sameAsMailing: Bool, jurisdictionEdited: Bool,
                      preservedPlace: String) -> String {
        let computed = Places.jurisdictionKey(
            country: sameAsMailing ? mailingCountry : jurisdictionCountry,
            region: sameAsMailing ? mailingRegion : jurisdictionRegion)
        if !sameAsMailing && !jurisdictionEdited && !preservedPlace.isEmpty
            && computed != preservedPlace {
            return preservedPlace
        }
        return computed
    }
}

/// What re-entering the wizard restores from a saved profile, as the
/// CLI's setup shows its saved answers as the prompt defaults.
struct ProfilePrefill {
    var text: [String: String] = [:]
    var toggles: [String: Bool] = [:]
    var emailEntries: [String] = []
    var aliasDomainEnabled = false
    var ownDomainEnabled = false
    var savedAliasDomain = ""
    var savedOwnDomain = ""
    var sameAsMailing = true
    var preservedPlace = ""
    var jurisdictionText: [String: String] = [:]
    var jurisdictionEdited = false

    static func make(from summary: Summary) -> ProfilePrefill {
        var prefill = ProfilePrefill()
        prefill.text = [
            "name": summary.name,
            "alias_domain": summary.aliasDomain,
            "own_domain": summary.ownDomain,
            "country": summary.country,
            "region": summary.region,
            "city": summary.city,
        ]
        prefill.toggles = ["reply_only": summary.replyOnly]
        prefill.emailEntries = summary.emails
        prefill.aliasDomainEnabled = !summary.aliasDomain.isEmpty
        prefill.ownDomainEnabled = !summary.ownDomain.isEmpty
        prefill.savedAliasDomain = summary.aliasDomain
        prefill.savedOwnDomain = summary.ownDomain
        prefill.preservedPlace = summary.place
        if Places.jurisdictionKey(country: summary.country, region: summary.region) == summary.place {
            prefill.sameAsMailing = true
        } else {
            // The saved place came from a different jurisdiction than the
            // mailing location: keep the mailing values for editing, and
            // preserve the saved place until the jurisdiction changes.
            prefill.sameAsMailing = false
            prefill.jurisdictionText = ["country": summary.country, "region": summary.region,
                                        "city": summary.city]
            prefill.jurisdictionEdited = false
        }
        return prefill
    }
}
