// The first-run splash: the agent animation, then the walkthrough — the CLI's order (animation,
// banner, menu). Played once per install (app-side UserDefaults, never the tool's records), skippable
// by tap or key, and a static final frame under reduced motion.

import SwiftUI

struct AgentView: View {
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame = 0
    @State private var finished = false

    private let cells: [Double] = Agent.luminance.map(Agent.cells(from:)) ?? []

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 24) {
                Canvas { context, size in
                    guard !cells.isEmpty else { return }
                    let cellWidth = size.width / Double(Agent.cols)
                    let cellHeight = size.height / Double(Agent.rows)
                    for y in 0..<Agent.rows {
                        for x in 0..<Agent.cols {
                            let (step, ink) = Agent.stepAndInk(x: x, y: y, frame: frame,
                                                                cell: cells[y * Agent.cols + x])
                            guard step > 0, ink < Agent.greens.count else { continue }
                            let color = Agent.greens[ink]
                            let radius = [0.0, 0.18, 0.32, 0.46][step] * min(cellWidth, cellHeight)
                            context.fill(Path(ellipseIn: CGRect(
                                x: Double(x) * cellWidth + cellWidth / 2 - radius,
                                y: Double(y) * cellHeight + cellHeight / 2 - radius,
                                width: radius * 2, height: radius * 2)),
                                with: .color(Color(red: color.r, green: color.g, blue: color.b)))
                        }
                    }
                }
                .frame(width: 630, height: 360)
                VStack(spacing: 6) {
                    Text("Fuck Data Brokers").font(.largeTitle.bold()).foregroundStyle(.white)
                    Text("Because \"We value your privacy\" is the funniest thing a data broker ever wrote.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .onTapGesture { dismiss() }
        .onKeyPress(.escape) { dismiss(); return .handled }
        .onKeyPress(.space) { dismiss(); return .handled }
        .onKeyPress(.return) { dismiss(); return .handled }
        .task {
            if reduceMotion {
                frame = 20  // a full, unfaded frame
                try? await Task.sleep(for: .milliseconds(600))
                dismiss()
                return
            }
            while frame < Agent.frames - 1, !finished {
                try? await Task.sleep(for: .milliseconds(Int(Agent.frameInterval * 1000)))
                if finished { break }
                frame += 1
            }
            dismiss()
        }
    }

    private func dismiss() {
        guard !finished else { return }
        finished = true
        onDismiss()
    }
}
