// The first-run agent, ported from intro.py: the embedded luminance must decode to the CLI's
// 105 x 120 samples, and the frame math must stay in range for every cell and frame.

import XCTest
@testable import FDBApp

final class AgentTests: XCTestCase {

    func test_luminance_decodes_to_the_cli_samples() {
        XCTAssertEqual(Agent.luminance?.count, 105 * 120)
        XCTAssertEqual(Agent.frames, 36)
        XCTAssertEqual(Agent.frameInterval, 0.08)
        XCTAssertEqual(Agent.greens.count, 12)
    }

    func test_cells_downsample_to_the_render_grid() {
        guard let luminance = Agent.luminance else {
            XCTFail("luminance must decode")
            return
        }
        let cells = Agent.cells(from: luminance)
        XCTAssertEqual(cells.count, Agent.cols * Agent.rows)
        XCTAssertTrue(cells.allSatisfy { $0 >= 0 && $0 <= 1 })
    }

    func test_fade_and_steps_stay_in_range() {
        XCTAssertEqual(Agent.fade(frame: 0), 0)
        XCTAssertEqual(Agent.fade(frame: 35), 0)
        XCTAssertGreaterThan(Agent.fade(frame: 20), 0.9)
        guard let luminance = Agent.luminance else { return }
        let cells = Agent.cells(from: luminance)
        for frame in 0..<Agent.frames {
            for index in 0..<cells.count {
                let (step, ink) = Agent.stepAndInk(x: index % Agent.cols, y: index / Agent.cols,
                                                    frame: frame, cell: cells[index])
                XCTAssertTrue((0...3).contains(step))
                XCTAssertTrue((0..<Agent.greens.count).contains(ink))
            }
        }
    }
}
