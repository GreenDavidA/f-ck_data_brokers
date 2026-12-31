// The Write letters screen, paged so one page never shows every control at
// once: how many (and which kind, if any), then the other filters, then —
// only for Hong Kong and Taiwan — the phone number the local phone-review
// services ask for. Rendered by both the sidebar ScreenView and the
// walkthrough's letters step, over the same LetterScreens.letters build.

import SwiftUI

enum LettersPage: CaseIterable {
    case count, filters, phone

    var title: String {
        switch self {
        case .count: return "How many, and which kind"
        case .filters: return "Filters"
        case .phone: return "Your phone number"
        }
    }
}

enum LettersPages {
    /// The phone page only exists where the CLI asks for a number:
    /// HKJunkCall and Whoscall, for Hong Kong and Taiwan places.
    static func needsPhone(place: String) -> Bool {
        place == "hong_kong" || place == "taiwan"
    }

    static func phonePrefix(place: String) -> String {
        place == "hong_kong" ? "+852" : "+886"
    }

    static func pages(place: String) -> [LettersPage] {
        needsPhone(place: place) ? [.count, .filters, .phone] : [.count, .filters]
    }
}

/// The "How many letters" stepper's range: the count is picked with
/// up/down buttons, never typed, so it always stays inside 1...20.
enum LettersLimit {
    static let range = 1...20

    /// The value to show and pipe for whatever text the binding holds:
    /// unparseable text falls back to the field's default of 20, and
    /// anything outside the range clamps to it.
    static func clamped(_ text: String) -> Int {
        min(max(Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 20,
                range.lowerBound), range.upperBound)
    }
}

/// "How many letters" as an up/down spinner (1–20), bound to the same
/// text value the screen's build pipes as --limit.
struct LettersLimitControl: View {
    @Binding var value: String

    private var intValue: Binding<Int> {
        Binding(get: { LettersLimit.clamped(value) },
                set: { value = String($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("How many letters").font(.callout)
            Stepper(value: intValue, in: LettersLimit.range) {
                Text("\(intValue.wrappedValue) letters")
            }
            .accessibilityLabel("How many letters")
            .onAppear { value = String(LettersLimit.clamped(value)) }
        }
    }
}

/// What Next refuses on a page, checked on tap only. The final Run still
/// runs the screen's own check, which covers the phone page too.
enum LettersValidation {
    static func nextRefusal(page: LettersPage, text: [String: String], toggles: [String: Bool]) -> String? {
        guard page == .count else { return nil }
        guard let limit = Int((text["limit"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)),
              LettersLimit.range.contains(limit) else {
            return "How many letters must be between 1 and 20."
        }
        if toggles["kindEnabled"] == true && (text["type"] ?? "").isEmpty {
            return "Pick a kind, or choose “Any kind of company”."
        }
        return nil
    }
}

/// The kind filter as a radio pair over a radio grid: "Any kind of
/// company" (the default) means every kind; "Only one kind of company"
/// enables the grid below, one kind is picked, and the number of letters
/// counts within that kind. The pair drives the same `kindEnabled`
/// toggle the screen's build reads, so the mapping is unchanged.
struct KindFilterControl: View {
    @Binding var enabled: Bool
    @Binding var selection: String

    private func radioRow(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                Text(title).font(.callout)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                radioRow("Any kind of company", selected: !enabled) { enabled = false }
                radioRow("Only one kind of company", selected: enabled) { enabled = true }
            }
            Text("A kind is what a company does with people's data. Pick “Any kind of company” to write to every kind. "
                + "Pick “Only one kind of company” and choose one: only companies of that kind are written to, and the number of letters counts within the kind picked.")
                .font(.caption).foregroundStyle(.secondary)
            // Two columns, each kind with its header and what it means;
            // the hyphenated key stays internal, as the piped value.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: 2),
                      alignment: .leading, spacing: 16) {
                ForEach(BrokerKinds.kindKeys, id: \.self) { key in
                    Button(action: { selection = key }) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: selection == key ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(selection == key ? Color.accentColor : Color.secondary)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(BrokerKinds.header(for: key)).font(.callout)
                                Text(BrokerKinds.description(for: key))
                                    .font(.caption).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(BrokerKinds.header(for: key)): \(BrokerKinds.description(for: key))")
                }
            }
            .disabled(!enabled)
        }
    }
}

/// One page of the letters form, drawn from the screen's own fields so the
/// mapping stays in one place. The warning field is never rendered here:
/// it is asked as a confirmation dialog on Run.
struct LettersPageView: View {
    let screen: Screen
    @Binding var text: [String: String]
    @Binding var toggles: [String: Bool]
    let place: String
    let page: LettersPage

    private func field(_ id: String) -> Field {
        screen.fields.first { $0.id == id }!
    }

    private func control(_ id: String) -> some View {
        let f = field(id)
        return FieldControl(field: f,
                            textValue: Binding(get: { text[f.id] ?? f.def },
                                               set: { text[f.id] = $0 }),
                            toggleValue: Binding(get: { toggles[f.id] ?? f.defOn },
                                                 set: { toggles[f.id] = $0 }),
                            labelAbove: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch page {
            case .count:
                LettersLimitControl(value: Binding(get: { text["limit"] ?? field("limit").def },
                                                   set: { text["limit"] = $0 }))
                KindFilterControl(
                    enabled: Binding(get: { toggles["kindEnabled"] ?? false },
                                     set: { toggles["kindEnabled"] = $0 }),
                    selection: Binding(get: { text["type"] ?? "" },
                                       set: { text["type"] = $0 }))
            case .filters:
                control("registered")
                control("match")
                // --everything only makes sense for a platform named with
                // --match (the CLI's own wording); the box appears only
                // once "Only names containing" holds something.
                if !(text["match"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    control("everything")
                }
            case .phone:
                Text("Only for Hong Kong and Taiwan: HKJunkCall and Whoscall ask for your own number, "
                    + "with country code (\(LettersPages.phonePrefix(place: place))). Use your own number only.")
                    .font(.caption).foregroundStyle(.secondary)
                control("myNumber")
                if toggles["myNumber"] == true {
                    control("myPhone")
                }
            }
        }
    }
}
