import Foundation
var bad = 0
func check(_ n: String, _ ok: Bool) { if !ok { bad += 1; print("FAIL", n) } }
/// Talks for six seconds, then reports the average pace, loudness and tallest point over the last three.
func talk(_ syllables: Double, _ loudness: Double) -> (pace: Double, loud: Double, tall: Double, wave: ButtonWave, end: Date) {
    let w = ButtonWave(); var t = Date(timeIntervalSince1970: 0), v = 0.05, pace = 0.0, loud = 0.0, tall = 0.0
    var seed: UInt64 = 7; func noise() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 40) / Double(1 << 24) - 0.5 }
    for f in 0..<360 {
        let s = Double(f) / 60
        if f % 3 == 0 {     // the recorder reports about 23 times a second
            let on = syllables > 0 ? (1 - cos(2 * .pi * s * syllables + 0.3 * sin(s))) / 2 : 0
            v = max(0, 0.05 + loudness * on * (1 + 0.4 * noise()) + 0.02 * noise())
        }
        w.step(to: t, voice: CGFloat(v), opening: true, recording: true, still: false)
        t += 1.0 / 60
        if f >= 180 {
            pace += Double(w.pace) / 180; loud += Double(w.loud) / 180
            for i in 0...2 { for p in w.points(line: i, width: 316, height: 32) { tall = max(tall, abs(Double(p.y) - 16)); check("inside", p.x >= 0 && p.x <= 316 && p.y >= 1 && p.y <= 31) } }
        }
    }
    return (pace, loud, tall, w, t)
}
let silent = talk(0, 0), slow = talk(2, 0.5), normal = talk(4, 0.5), fast = talk(6.5, 0.5), soft = talk(4, 0.12), shout = talk(4, 0.8)
for (n, r) in [("silent", silent), ("slow", slow), ("normal", normal), ("fast", fast), ("soft", soft), ("loud", shout)] { print(n, String(format: "pace %.2f loud %.2f tall %.1f", r.pace, r.loud, r.tall)) }
check("silence is slow", silent.pace < 0.1); check("silence is low", silent.tall < 5)
check("slow < normal < fast", slow.pace + 0.15 < normal.pace && normal.pace + 0.15 < fast.pace)
check("soft < normal < loud", soft.tall + 1.5 < normal.tall && normal.tall < shout.tall)
check("opens fully", abs(shout.wave.open - 1) < 0.01)
var t = shout.end
for _ in 0..<60 { t += 1.0 / 60; shout.wave.step(to: t, voice: 0, opening: false, recording: false, still: false) }
check("closes in a second", abs(shout.wave.width(in: 316) - 64) < 1)
let late = ButtonWave(); t = Date()     // dropped frames must not shake it
for _ in 0..<80 { t += 0.05; late.step(to: t, voice: 0.3, opening: true, recording: true, still: false); check("steady", late.open > -0.05 && late.open < 1.1) }
print(bad == 0 ? "all pass" : "\(bad) failed")
