// The first-run agent, ported from intro.py: the embedded luminance must decode to the CLI's
// 105 x 120 samples, and the frame math must stay in range for every cell and frame.
//
// Swift Testing: pure, no Config or I/O.

import Testing
@testable import FDBApp

@Suite("Agent")
struct AgentTests {

    @Test("luminance decodes to the CLI samples")
    func luminanceDecodesToTheCLISamples() {
        #expect(Agent.luminance?.count == 105 * 120)
        #expect(Agent.frames == 36)
        #expect(Agent.frameInterval == 0.08)
        #expect(Agent.greens.count == 12)
    }

    @Test("cells downsample to the render grid")
    func cellsDownsampleToTheRenderGrid() {
        guard let luminance = Agent.luminance else {
            Issue.record("luminance must decode")
            return
        }
        let cells = Agent.cells(from: luminance)
        #expect(cells.count == Agent.cols * Agent.rows)
        #expect(cells.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    @Test("fade and steps stay in range")
    func fadeAndStepsStayInRange() {
        #expect(Agent.fade(frame: 0) == 0)
        #expect(Agent.fade(frame: 35) == 0)
        #expect(Agent.fade(frame: 20) > 0.9)
        guard let luminance = Agent.luminance else { return }
        let cells = Agent.cells(from: luminance)
        for frame in 0..<Agent.frames {
            for index in 0..<cells.count {
                let (step, ink) = Agent.stepAndInk(x: index % Agent.cols, y: index / Agent.cols,
                                                   frame: frame, cell: cells[index])
                #expect((0...3).contains(step))
                #expect((0..<Agent.greens.count).contains(ink))
            }
        }
    }
}
