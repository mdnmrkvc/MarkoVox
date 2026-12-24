import Foundation
struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; return x } }
var rng = RNG(s: 5)
func U() -> Double { Double.random(in: 0..<1, using: &rng) }
func N(_ s: Double) -> Double { s * (-2 * log(1 - U())).squareRoot() * cos(2 * .pi * U()) }
let K = "app/LocalWhisperKeyboard/"
let e = TypingEngine(); e.load(try! String(contentsOfFile: K + "words.txt", encoding: .utf8)); e.loadPairs(try! Data(contentsOf: URL(fileURLWithPath: K + "bigrams.bin")))
func near(_ x: Double, _ y: Double) -> Character { TypingEngine.layout.min { max(abs($0.value.x - x), abs($0.value.y - y) / 1.35) < max(abs($1.value.x - x), abs($1.value.y - y) / 1.35) }!.key }
let lines = try! String(contentsOfFile: "test.txt", encoding: .utf8).split(separator: "\n").prefix(500)
for s in [0.0, 0.15, 0.2, 0.27, 0.34] { rng = RNG(s: 1); var n = 0, a = 0, b = 0, w = 0, wa = 0, wb = 0; var t = 0.0, worst = 0.0
  for l in lines { var p: String? = nil; for word in l.split(separator: " ").map(String.init) { defer { p = word }; var pre = ""; var oa = true, ob = true
    for c in word where c != "'" { let k = TypingEngine.layout[c]!; let x = Double(k.x) + N(s), y = Double(k.y) + N(s); let m = near(x, y)
      let t0 = Date(); let odds = e.letterOdds(typed: pre, after: p); let d = Date().timeIntervalSince(t0); t += d; worst = max(worst, d)
      let r = TypingEngine.letter(at: CGPoint(x: x, y: y), nearest: m, odds: odds)
      n += 1; if m == c { a += 1 } else { oa = false }; if r == c { b += 1 } else { ob = false }; pre.append(r) }
    w += 1; if oa { wa += 1 }; if ob { wb += 1 } } }
  print(s, "letters right", 100 * Double(a) / Double(n), "->", 100 * Double(b) / Double(n), "| words clean", 100 * Double(wa) / Double(w), "->", 100 * Double(wb) / Double(w), "| ms", t / Double(n) * 1000, "max", worst * 1000) }
// Dead-centre taps must always give the key pressed, whatever the word.
var wrong = 0; for q in ["", "q", "th", "xz", "keybo"] { let o = e.letterOdds(typed: q, after: nil); for (c, k) in TypingEngine.layout where TypingEngine.letter(at: k, nearest: c, odds: o) != c { wrong += 1 } }; print("centre overrides", wrong)
for p in ["thank", "going", "see", "i", "can't", "zzz"] { print(p, e.nextWords(after: p)) }
var ts = 0.0; for q in ["t", "th", "keybo", "a", "s", "xj"] { let t0 = Date(); _ = e.suggestions(for: q); ts = max(ts, Date().timeIntervalSince(t0)) }; print("suggest max ms", ts * 1000)
