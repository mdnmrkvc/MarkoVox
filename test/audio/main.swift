import Foundation
func make(_ secs: Double, _ f: (Double) -> Double) -> Data { let s = (0..<Int(secs * 16000)).map { Int16(max(-32767, min(32767, f(Double($0) / 16000) * 32767))) }; return s.withUnsafeBytes { Data($0) } }
func talk(_ a: Double, _ hum: Double) -> Data { make(3) { t in (sin(t * 7) > -0.2 ? a * sin(t * 1400) * abs(sin(t * 21)) : 0) + Double.random(in: -hum...hum) } }
func rms(_ d: Data) -> Double { let s = d.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }; return (s.reduce(0) { $0 + pow(Double($1) / 32768, 2) } / Double(s.count)).squareRoot() }
func peak(_ d: Data) -> Double { d.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { abs(Double($0)) / 32768 }.max()! } }
for (n, d) in [("all zeros", make(2) { _ in 0 }), ("stuck offset", make(2) { _ in 0.01 }), ("empty quiet room", make(2) { _ in Double.random(in: -0.0004...0.0004) }), ("very quiet talking", talk(0.004, 0.0003)), ("quiet talking", talk(0.015, 0.0004)), ("normal", talk(0.1, 0.001)), ("loud", talk(0.6, 0.002)), ("0.1s clip", make(0.1) { sin($0 * 900) * 0.1 })] {
  let l = SpeechAudio.levelled(d); print(n.padding(toLength: 20, withPad: " ", startingAt: 0), SpeechAudio.check(d), String(format: "level %.4f -> %.3f peak %.2f", rms(d), rms(l), peak(l)), l.count == d.count) }
let h = ["Groq", "MarkoVox"]
for (t, want) in [("www.groq.com", true), ("Groq, MarkoVox.", true), ("https://groq.com", true), ("Groq", true), ("Meet me at noon.", false), ("Check www.groq.com for the key.", false), ("I use Groq", false), ("", false)] { print(SpeechAudio.looksInvented(t, hints: h) == want ? "ok" : "FAIL", t) }
let odd = Data([1, 2, 3, 4, 5]).dropFirst(); print(SpeechAudio.check(Data(odd)), SpeechAudio.check(odd), SpeechAudio.levelled(Data()).count)
