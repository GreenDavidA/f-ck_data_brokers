// Region prefills, offered only where a list removes a later ambiguity:
// US states (coverage.state_code), Canadian provinces and territories
// (coverage.resolve's province check), and the four China-region
// disambiguations (regions.PLACES / COUNTRIES). Everywhere else the
// region stays free text, as in the CLI. The US list is coverage.STATES,
// in display form; tests/test_macos_subdivisions.py compares it (and the
// China four) with the CLI so an upstream change fails loudly. Canada's
// provinces and territories have no canonical list in the CLI (resolve only
// names the outside-Quebec set), so this is the standard thirteen.

import Foundation

enum Subdivisions {
    /// US states and the District of Columbia, alphabetical by display name.
    static let us: [String] = [
        "Alabama", "Alaska", "Arizona", "Arkansas", "California", "Colorado",
        "Connecticut", "Delaware", "District of Columbia", "Florida", "Georgia",
        "Hawaii", "Idaho", "Illinois", "Indiana", "Iowa", "Kansas", "Kentucky",
        "Louisiana", "Maine", "Maryland", "Massachusetts", "Michigan",
        "Minnesota", "Mississippi", "Missouri", "Montana", "Nebraska", "Nevada",
        "New Hampshire", "New Jersey", "New Mexico", "New York",
        "North Carolina", "North Dakota", "Ohio", "Oklahoma", "Oregon",
        "Pennsylvania", "Rhode Island", "South Carolina", "South Dakota",
        "Tennessee", "Texas", "Utah", "Vermont", "Virginia", "Washington",
        "West Virginia", "Wisconsin", "Wyoming",
    ]

    /// Canadian provinces and territories, alphabetical.
    static let canada: [String] = [
        "Alberta", "British Columbia", "Manitoba", "New Brunswick",
        "Newfoundland and Labrador", "Northwest Territories", "Nova Scotia",
        "Nunavut", "Ontario", "Prince Edward Island", "Quebec", "Saskatchewan",
        "Yukon",
    ]

    /// The four China regions, in display form (regions.PLACES keys).
    static let china: [String] = ["China", "Hong Kong", "Macao", "Taiwan"]

    /// The prefill list for the country just picked, or nil for free text.
    /// Matching mirrors RegionPrompt's country normalisation.
    static func options(for country: String) -> [String]? {
        let key = country.lowercased().replacingOccurrences(of: ".", with: "")
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        switch key {
        case "us", "usa", "united states", "united states of america":
            return us
        case "ca", "can", "canada":
            return canada
        case "china":
            return china
        default:
            return nil
        }
    }
}
