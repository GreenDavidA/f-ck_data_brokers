// Region prefills, offered where a closed set exists: US states
// (coverage.state_code), Canadian provinces and territories
// (coverage.resolve's province check), the 47 Japanese prefectures and
// the Australian states and territories. Everywhere else the region
// stays free text, as in the CLI. The US list is coverage.STATES, in
// display form; tests/test_macos_subdivisions.py compares it with the
// CLI so an upstream change fails loudly. Canada, Japan and Australia
// have no canonical list in the CLI, so those are the standard sets,
// pinned in the same test. China is deliberately absent: Hong Kong,
// Macao and Taiwan are country values, not regions.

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

    /// The 47 Japanese prefectures, alphabetical.
    static let japan: [String] = [
        "Aichi", "Akita", "Aomori", "Chiba", "Ehime", "Fukui", "Fukuoka",
        "Fukushima", "Gifu", "Gunma", "Hiroshima", "Hokkaido", "Hyogo",
        "Ibaraki", "Ishikawa", "Iwate", "Kagawa", "Kagoshima", "Kanagawa",
        "Kochi", "Kumamoto", "Kyoto", "Mie", "Miyagi", "Miyazaki", "Nagano",
        "Nagasaki", "Nara", "Niigata", "Oita", "Okayama", "Okinawa", "Osaka",
        "Saga", "Saitama", "Shiga", "Shimane", "Shizuoka", "Tochigi",
        "Tokushima", "Tokyo", "Tottori", "Toyama", "Wakayama", "Yamagata",
        "Yamaguchi", "Yamanashi",
    ]

    /// The Australian states and territories, alphabetical.
    static let australia: [String] = [
        "Australian Capital Territory", "New South Wales", "Northern Territory",
        "Queensland", "South Australia", "Tasmania", "Victoria",
        "Western Australia",
    ]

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
        case "jp", "jpn", "japan", "日本":
            return japan
        case "au", "aus", "australia":
            return australia
        default:
            return nil
        }
    }
}
