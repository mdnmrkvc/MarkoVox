import SwiftUI

/// Moves the line art: how far it has opened, how loud the voice is, how far it has flowed.
final class LineMotion {
    var voice: CGFloat = 0              // latest loudness, 0...1
    private(set) var open: CGFloat = 0
    private(set) var level: CGFloat = 0
    private(set) var time: Double = 0
    var calm = false                    // slower and softer, for the full screen
    var murmur = false                  // a gentle steady ripple, while transcribing
    // The room's hum and this voice's loud moments, tracked so quiet and loud talkers both fill the lines.
    private var floor: CGFloat = 0.06
    private var peak: CGFloat = 0.24
    private var tuned = false
    private var last: Date?

    func step(to now: Date, opening: Bool, still: Bool) {
        let dt = min(0.05, max(0, now.timeIntervalSince(last ?? now)))
        last = now
        if !still { time += dt * (calm ? 0.6 + 0.4 * Double(level) : 1 + 0.9 * Double(level)) }
        open += ((opening ? 1 : 0) - open) * CGFloat(1 - exp(-dt * 6))
        let goal = !opening ? 0 : (murmur ? 0.14 : heard(dt))
        level += (goal - level) * CGFloat(1 - exp(-dt * (goal > level ? (calm ? 9 : 26) : (calm ? 3.5 : 8))))   // quick up, soft down
        if !opening, open < 0.004 { open = 0; level = 0 }
    }

    /// Loudness between the room's hum (0) and this voice's loud moments (1).
    private func heard(_ dt: Double) -> CGFloat {
        let v = min(1, max(0, voice))
        if !tuned, v > 0 {                  // start from what the room sounds like right now
            tuned = true
            floor = min(v, 0.2) * 0.95
            peak = floor + 0.16
        }
        floor += (v - floor) * CGFloat(1 - exp(-dt * (v < floor ? 6 : 0.2)))
        floor = min(floor, 0.3)
        peak += (v - peak) * CGFloat(1 - exp(-dt * (v > peak ? 10 : 0.25)))
        peak = max(peak, floor + 0.09)      // so silence never gets blown up
        let x = (v - floor - 0.015) / (peak - floor - 0.015)
        return CGFloat(pow(Double(min(1, max(0, x))), 0.65))
    }

    func rest() { open = 0; level = 0; voice = 0; murmur = false; tuned = false; last = nil }

    /// Height of line `i` at `u` (0...1 across), between -1 and 1 and flat at both ends.
    func wave(_ u: Double, line i: Int) -> CGFloat {
        let k = Double(i)
        let shape = sin(u * 9 + time * 2.6 + k * 0.75) * 0.6
            + sin(u * 17 - time * 3.7 + k * 1.3) * 0.28
            + sin(u * 31 + time * 5.1 + k * 2.1) * 0.12
        return CGFloat(pow(max(0, sin(.pi * u)), 0.9) * tanh(shape * 1.7) / tanh(1.7))      // rounder, fuller curves
    }

    func path(line i: Int, y: CGFloat, height: CGFloat, from x0: CGFloat, width: CGFloat) -> Path {
        Path { p in
            let steps = 90
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let point = CGPoint(x: x0 + width * CGFloat(u), y: y + height * wave(u, line: i))
                if s == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
        }
    }
}

/// Three lines that follow the voice, for the keyboard's bar.
struct VoiceStrip: View {
    var level: CGFloat
    var tint: Color
    var murmur = false
    @State private var motion = LineMotion()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { canvas, size in
                motion.voice = level
                motion.murmur = murmur
                motion.step(to: context.date, opening: true, still: still)
                for i in [0, 2, 1] {
                    let main = i == 1
                    let reach = (size.height / 2 - 1.5) * (main ? 1 : 0.72) * (0.1 + 0.9 * motion.level)
                    canvas.stroke(motion.path(line: i, y: size.height / 2, height: reach, from: 1, width: size.width - 2),
                                  with: .color(tint.opacity(main ? 1 : 0.35)),
                                  style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
