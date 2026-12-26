import Foundation

/// The dictate button's lines: three strokes sharing one wave. At rest it breathes; while recording,
/// loudness sets how tall it gets and the pace of speech sets how fast it runs.
final class ButtonWave {
    /// Twice as wide as the bar is tall.
    static func restingWidth(for height: CGFloat) -> CGFloat { height * 2 }

    private(set) var open: CGFloat = 0      // 0 the small button, 1 across the bar
    private(set) var live: CGFloat = 0      // fades in the timer and stop mark
    private(set) var loud: CGFloat = 0
    private(set) var pace: CGFloat = 0      // 0 slow talking, 1 fast
    private var speed: CGFloat = 0
    private var drift = 0.2
    private var breathTime = 0.0
    // Following the voice
    private var quick: CGFloat = 0, slow: CGFloat = 0, peak: CGFloat = 0, hum: CGFloat = 0.05
    private var bursts: Double = 0          // per second
    private var ready = true
    private var recent = [CGFloat](repeating: 0, count: 40)     // loudness over the last 2/3 second, newest first
    private var recentClock = 0.0
    private var last: Date?

    /// `voice` is the raw loudness, 0...1.
    func step(to now: Date, voice: CGFloat, opening: Bool, recording: Bool, still: Bool) {
        let dt = min(0.05, max(0, now.timeIntervalSince(last ?? now)))
        last = now
        follow(recording ? voice : 0, dt, recording)

        // Where this instant sits between the room's hum and the voice's peaks, so each syllable kicks
        // and each gap drops. How loud the voice really is then decides how far the kick goes.
        let beat = min(1, max(0, (voice - hum - 0.012) / max(0.07, peak - hum - 0.012)))
        let strength = CGFloat(pow(Double(min(1, max(0, (peak - 0.04) / 0.56))), 0.55))
        let goal = recording ? CGFloat(pow(Double(beat), 0.95)) * (0.3 + 0.7 * strength) : 0.08
        loud += (goal - loud) * ease(dt, goal > loud ? 45 : 17)
        recentClock += dt
        while recentClock >= 1.0 / 60 {
            recentClock -= 1.0 / 60
            recent.removeLast(); recent.insert(loud, at: 0)
        }

        let target: CGFloat = opening ? 1 : 0
        if still {
            open = target; live = recording ? 1 : 0
            return
        }
        // Two half steps keep the spring steady when a frame is late.
        for _ in 0..<2 {
            speed += ((target - open) * 190 - speed * 25) * CGFloat(dt / 2)
            open += speed * CGFloat(dt / 2)
        }
        live += ((recording ? 1 : 0) - live) * ease(dt, 9)
        drift = (drift + dt * (0.133 + 1.35 * Double(pace) + (recording ? 0.45 * Double(loud) : 0))).truncatingRemainder(dividingBy: 5)
        breathTime += dt
    }

    /// Counts the bursts of loudness that syllables make.
    private func follow(_ voice: CGFloat, _ dt: Double, _ recording: Bool) {
        guard recording else {
            quick = 0; slow = 0; peak = 0; hum = 0.05; bursts = 0; ready = true
            pace += (0 - pace) * ease(dt, 4)
            return
        }
        quick += (voice - quick) * ease(dt, 32)
        slow += (voice - slow) * ease(dt, 5)
        peak += (voice - peak) * ease(dt, voice > peak ? 16 : 0.7)
        hum = min(0.2, hum + (voice - hum) * ease(dt, voice < hum ? 8 : 0.12))
        bursts *= exp(-dt / 1.1)
        if ready, quick > slow * 1.06 + 0.008 { ready = false; bursts += 1 / 1.1 }
        if !ready, quick < slow { ready = true }
        let goal = CGFloat(min(1, max(0, (bursts - 1.2) / 3.4)))
        pace += (goal - pace) * ease(dt, 4)
    }

    private func ease(_ dt: Double, _ rate: Double) -> CGFloat { CGFloat(1 - exp(-dt * rate)) }
    private func mix(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat { a + (b - a) * k }

    /// Loudness that many frames ago, averaged with its neighbours so the line stays smooth.
    private func heardLately(_ frames: Double) -> CGFloat {
        let i = Int(frames), part = CGFloat(frames - Double(i))
        func around(_ i: Int) -> CGFloat {
            let near = recent[max(0, i - 2)...min(recent.count - 1, i + 2)]
            return near.reduce(0, +) / CGFloat(near.count)
        }
        return mix(around(i), around(i + 1), part)
    }

    func width(in full: CGFloat, height: CGFloat = 32) -> CGFloat { min(full, max(0, mix(Self.restingWidth(for: height), full, open))) }

    /// Points of a line inside a button of this width. Line 1 is the bold one, 0 and 2 the thin pair.
    func points(line: Int, width: CGFloat, height: CGFloat) -> [CGPoint] {
        let e = min(1, max(0, open))
        let grow = height / 32
        let left = mix(10, 16, e) * grow, right = width - mix(10, mix(16, 76, live), e) * grow
        let breath = CGFloat(1 - cos(2 * .pi * breathTime / 5.4)) / 2
        let side: CGFloat = line == 1 ? 0 : (line == 0 ? 1 : -1)
        let cycles = Double(mix(1.3, 3.2 + 0.9 * pace, e)), taper = Double(mix(1, 0.6, e))
        let steps = e > 0.05 ? 110 : 44
        return (0...steps).map { s in
            let u = Double(s) / Double(steps)
            let ends = CGFloat(pow(max(0, sin(.pi * u)), taper))
            let swell = mix(1, CGFloat(0.88 + 0.12 * sin(2 * .pi * (0.8 * u - drift * 0.4))), e)
            // A burst of voice blooms in the middle and rolls out to both ends.
            let heard = heardLately(abs(u - 0.5) * 2 * 9)
            let tall = mix(3 + 2 * breath, 1.3 + 13.6 * heard, e)
            let reach = side == 0 ? 1 : side * mix(0.35, 0.85, heard * e)
            let y = height / 2 + grow * tall * reach * ends * swell * CGFloat(sin(2 * .pi * (cycles * u - drift)))
            return CGPoint(x: left + (right - left) * CGFloat(u), y: y)
        }
    }
}
