// The place keys the tool accepts, embedded so the app can offer them as a picker and check a saved place
// without running the CLI. Generated from laws.PLACES; tests/test_macos_places.py compares this list with
// the CLI source, so an upstream addition fails loudly here instead of silently staling the picker.

import Foundation

enum Places {
    /// Keys in laws.PLACES order.
    static let keys: [String] = [
        "california",
        "colorado",
        "connecticut",
        "delaware",
        "indiana",
        "iowa",
        "kentucky",
        "maryland",
        "minnesota",
        "montana",
        "nebraska",
        "new_hampshire",
        "new_jersey",
        "oregon",
        "rhode_island",
        "tennessee",
        "texas",
        "utah",
        "virginia",
        "us_other",
        "quebec",
        "canada_other",
        "eu",
        "spain",
        "austria",
        "netherlands",
        "sweden",
        "france",
        "uk",
        "brazil",
        "australia",
        "new_zealand",
        "switzerland",
        "mexico",
        "south_africa",
        "japan",
        "chile",
        "argentina",
        "colombia",
        "ecuador",
        "peru",
        "uruguay",
        "israel",
        "india",
        "nepal",
        "bhutan",
        "turkey",
        "south_korea",
        "singapore",
        "hong_kong",
        "taiwan",
        "thailand",
        "vietnam",
        "albania",
        "bosnia_herzegovina",
        "kosovo",
        "montenegro",
        "north_macedonia",
        "serbia",
        "ukraine",
        "moldova",
        "costa_rica",
        "el_salvador",
        "nicaragua",
        "panama",
        "dominican_republic",
        "jamaica",
        "barbados",
        "bahamas",
        "belize",
        "guatemala",
        "honduras",
        "trinidad_tobago",
        "guyana",
        "suriname",
        "paraguay",
        "philippines",
        "china",
        "macao",
        "other",
    ]

    /// Display names, as laws.PLACES gives them.
    static let names: [String: String] = [
        "california": "California",
        "colorado": "Colorado",
        "connecticut": "Connecticut",
        "delaware": "Delaware",
        "indiana": "Indiana",
        "iowa": "Iowa",
        "kentucky": "Kentucky",
        "maryland": "Maryland",
        "minnesota": "Minnesota",
        "montana": "Montana",
        "nebraska": "Nebraska",
        "new_hampshire": "New Hampshire",
        "new_jersey": "New Jersey",
        "oregon": "Oregon",
        "rhode_island": "Rhode Island",
        "tennessee": "Tennessee",
        "texas": "Texas",
        "utah": "Utah",
        "virginia": "Virginia",
        "us_other": "Another US state",
        "quebec": "Quebec",
        "canada_other": "Canada, outside Quebec",
        "eu": "European Union, Norway, Iceland or Liechtenstein",
        "spain": "Spain",
        "austria": "Austria",
        "netherlands": "Netherlands",
        "sweden": "Sweden",
        "france": "France",
        "uk": "United Kingdom",
        "brazil": "Brazil",
        "australia": "Australia",
        "new_zealand": "New Zealand",
        "switzerland": "Switzerland",
        "mexico": "Mexico",
        "south_africa": "South Africa",
        "japan": "Japan",
        "chile": "Chile",
        "argentina": "Argentina",
        "colombia": "Colombia",
        "ecuador": "Ecuador",
        "peru": "Peru",
        "uruguay": "Uruguay",
        "israel": "Israel",
        "india": "India",
        "nepal": "Nepal",
        "bhutan": "Bhutan",
        "turkey": "Türkiye",
        "south_korea": "South Korea",
        "singapore": "Singapore",
        "hong_kong": "Hong Kong",
        "taiwan": "Taiwan",
        "thailand": "Thailand",
        "vietnam": "Vietnam",
        "albania": "Albania",
        "bosnia_herzegovina": "Bosnia and Herzegovina",
        "kosovo": "Kosovo",
        "montenegro": "Montenegro",
        "north_macedonia": "North Macedonia",
        "serbia": "Serbia",
        "ukraine": "Ukraine",
        "moldova": "Moldova",
        "costa_rica": "Costa Rica",
        "el_salvador": "El Salvador",
        "nicaragua": "Nicaragua",
        "panama": "Panama",
        "dominican_republic": "Dominican Republic",
        "jamaica": "Jamaica",
        "barbados": "Barbados",
        "bahamas": "The Bahamas",
        "belize": "Belize",
        "guatemala": "Guatemala",
        "honduras": "Honduras",
        "trinidad_tobago": "Trinidad and Tobago",
        "guyana": "Guyana",
        "suriname": "Suriname",
        "paraguay": "Paraguay",
        "philippines": "Philippines",
        "china": "Mainland China",
        "macao": "Macao",
        "other": "Anywhere else",
    ]

    static func isValid(_ key: String) -> Bool { keys.contains(key) }

    /// The place key a jurisdiction country + region maps to, for the
    /// walkthrough's third page. The mailing-location dropdowns are the
    /// only inputs; the mapping is the CLI's own: a US state with a
    /// privacy law is its own key, other US states are us_other; Quebec
    /// is its own key, other provinces are canada_other; the rest map
    /// one-to-one, and anything else is the catch-all.
    static func jurisdictionKey(country: String, region: String) -> String {
        let stateKey = region.lowercased().replacingOccurrences(of: " ", with: "_")
        switch country {
        case "United States":
            return ["california", "colorado", "connecticut", "delaware", "indiana", "iowa",
                    "kentucky", "maryland", "minnesota", "montana", "nebraska",
                    "new_hampshire", "new_jersey", "oregon", "rhode_island",
                    "tennessee", "texas", "utah", "virginia"].contains(stateKey) ? stateKey : "us_other"
        case "Canada":
            return region == "Quebec" ? "quebec" : "canada_other"
        case "United Kingdom": return "uk"
        case "Japan": return "japan"
        case "Australia": return "australia"
        case "European Union": return "eu"
        case "China": return "china"
        case "Hong Kong": return "hong_kong"
        case "Macao": return "macao"
        case "Taiwan": return "taiwan"
        default: return "other"
        }
    }

    /// The picker values, sorted by display name — the CLI's dict order is
    /// append history, not a presentation order. The values piped stay the
    /// keys; only what the user reads is sorted.
    static var options: [String] {
        [""] + keys.sorted {
            (names[$0] ?? $0).lowercased() < (names[$1] ?? $1).lowercased()
        }
    }
}
