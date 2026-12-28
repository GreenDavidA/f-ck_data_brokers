// The first-run walkthrough as the whole window. One step at a time, in the CLI Get-started order:
// the screen for the step opens in place, and Next on an unfinished step is the skip record (D5).
// Done is state.json / mail.json truth, re-checked on every render; a skip never hides a step that
// is done in the terminal.

import SwiftUI

struct WalkthroughView: View {
    @ObservedObject var tool: Tool
    @ObservedObject var records: Records
    @ObservedObject var config: Config

    @State private var stepIndex = 0
    @State private var openingScreen = false

    private var summary: Summary? {
        if case .loaded(let summary) = records.load { return summary }
        return nil
    }

    private var mail: MailFacts { MailFacts.load(fromPath: config.mailFile) }

    private func status(of step: WalkthroughStep) -> String {
        if let summary, step.isDone(summary: summary, mail: mail) { return "Done" }
        if WalkthroughSkip.skipped.contains(step.id) { return "Skipped" }
        return "Not done"
    }

    var body: some View {
        if openingScreen, let summary, let screen = Catalog.screens.first(where: { $0.id == WalkthroughStep.allCases[stepIndex].destination }) {
            VStack(alignment: .leading, spacing: 12) {
                Button("← Back to the checklist") { openingScreen = false }
                ScreenView(tool: tool, records: records, screen: screen)
            }
            .padding()
        } else if stepIndex < WalkthroughStep.allCases.count {
            let step = WalkthroughStep.allCases[stepIndex]
            VStack(alignment: .leading, spacing: 14) {
                Text("Getting started").font(.title.bold())
                Text("Step \(stepIndex + 1) of \(WalkthroughStep.allCases.count): \(step.title)")
                ForEach(WalkthroughStep.allCases) { listed in
                    HStack {
                        Text(listed.title)
                        Spacer()
                        Text(status(of: listed)).foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
                Divider()
                Text(step.blurb).font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button("Open \(step.title)") { openingScreen = true }
                    Button(status(of: step) == "Done" ? "Next" : "Skip for now") { advance() }
                    if stepIndex > 0 {
                        Button("Back") { stepIndex -= 1 }
                    }
                }
                Text("Next on an unfinished step records a skip in this app only — the step stays on the list, "
                    + "and doing it in a terminal still counts as Done here.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                Text("Setup is done").font(.title.bold())
                Text("Every step is Done or Skipped. The Dashboard is your landing view from now on; "
                    + "you can reopen this walkthrough any time from Settings, or with \"Continue setup\".")
                Button("Go to the Dashboard") {
                    config.walkthroughDismissed = true
                    config.showWalkthrough = false
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func advance() {
        let step = WalkthroughStep.allCases[stepIndex]
        if !(summary.map { step.isDone(summary: $0, mail: mail) } ?? false) {
            WalkthroughSkip.mark(step)
        }
        openingScreen = false
        stepIndex += 1
    }
}
