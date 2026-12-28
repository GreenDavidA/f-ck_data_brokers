// The first-run agent, ported from intro.py: a 105 x 120 luminance portrait down-sampled to a
// 105 x 60 dot grid, 36 frames at 80 ms, a brightness wave sweeping across it, dots in a 12-step
// green ramp chosen with Bayer dithering, fading in and out with a smoothstep. The CLI renders it
// as ·•● characters; the splash renders the same steps as circles of increasing radius.

import Foundation

enum Agent {
    static let cols = 105
    static let rows = 60
    static let frames = 36
    static let frameInterval: TimeInterval = 0.08

    static let greens: [ColorValue] = [
        "122418", "1a3421", "22452b", "305a37", "406e43", "51834e",
        "65965c", "7ba96c", "92bb7e", "aacc93", "c2dfa9", "def3c8",
    ].compactMap(ColorValue.init(hex:))

    struct ColorValue: Equatable {
        let r, g, b: Double
        init?(hex: String) {
            guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
        }
    }

    /// Decode the embedded luminance (105 x 120 samples), or nil if the data is damaged.
    static var luminance: [UInt8]? {
        guard let data = Data(base64Encoded: AgentData.luminanceBase64),
              data.count == cols * 120 else { return nil }
        return [UInt8](data)
    }

    /// Down-sample to the 105 x 60 cell grid, as intro.py does: mean lifted toward the brightest sample.
    static func cells(from luminance: [UInt8]) -> [Double] {
        guard luminance.count == cols * 120 else { return [] }
        var result: [Double] = []
        result.reserveCapacity(cols * rows)
        for y in 0..<rows {
            for x in 0..<cols {
                var samples: [Double] = []
                for sy in (y * 120 / rows)..<((y + 1) * 120 / rows) {
                    for sx in (x * cols / cols)..<((x + 1) * cols / cols) {
                        samples.append(Double(luminance[sy * cols + sx]))
                    }
                }
                let mean = samples.reduce(0, +) / Double(samples.count)
                result.append((mean + 0.45 * ((samples.max() ?? mean) - mean)) / 255)
            }
        }
        return result
    }

    static func fade(frame: Int) -> Double {
        let raw = min(1.0, Double(frame) / 8, Double(frames - 1 - frame) / 8)
        let clamped = max(0, raw)
        return clamped * clamped * (3 - 2 * clamped)
    }

    private static let bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
    private static let coverage = [0.0, 0.3, 0.6, 1.0]

    /// The dot step (0 blank, 1 ·, 2 •, 3 ●) and the green-ramp index for one cell in one frame.
    static func stepAndInk(x: Int, y: Int, frame: Int, cell: Double) -> (step: Int, ink: Int) {
        let distance = (Double(x) / Double(cols) + 0.22 * Double(y) / Double(rows)
                        - ((Double(frame) - 8) / 19 * 1.8 - 0.4)) / 0.10
        let peak = min(1, cell * (1 + 0.42 * exp(-distance * distance)))
        let level = fade(frame: frame) * 0.95 * pow(peak, 0.85)
        let threshold = floor(level * 3 + Double(bayer[y % 4 * 4 + x % 4]) / 16 + 0.03)
        let step = max(0, min(3, Int(threshold)))
        guard step > 0 else { return (0, 0) }
        let gain = min(1, (level + 0.06) / coverage[step])
        let ink = Int(round(11 * sqrt(peak) * (0.3 + 0.7 * gain)))
        return (step, max(0, min(greens.count - 1, ink)))
    }
}
