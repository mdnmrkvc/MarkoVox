// Simulated thumb typing: how often auto-correct repairs a slip, and how often it damages a good word.
//   swiftc -O app/LocalWhisperKeyboard/TypingEngine.swift test/typing/main.swift -o /tmp/typing && /tmp/typing
import Foundation
struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; return x } }
var rng = RNG(s: 3)
func U() -> Double { Double.random(in: 0..<1, using: &rng) }
func N(_ s: Double) -> Double { s * (-2 * log(1 - U())).squareRoot() * cos(2 * .pi * U()) }
let K = "app/LocalWhisperKeyboard/"
let e = TypingEngine()
e.load(try! String(contentsOfFile: K + "words.txt", encoding: .utf8))
e.loadPairs(try! Data(contentsOf: URL(fileURLWithPath: K + "bigrams.bin")))
func near(_ x: Double, _ y: Double) -> Character {
    TypingEngine.layout.min { max(abs($0.value.x - x), abs($0.value.y - y) / 1.35) < max(abs($1.value.x - x), abs($1.value.y - y) / 1.35) }!.key
}
func correct(_ typed: String, _ taps: [CGPoint], _ previous: String?) -> String {
    e.correction(for: typed, taps: taps, after: previous) ?? typed
}
let text = """
thank you so much for the help today
can you send me the report when you get a chance
i will be there in about twenty minutes
let me know what time works best for you
we should probably talk about this tomorrow morning
the meeting was moved to next week because of the holiday
did you see the game last night it was amazing
i am heading home now do we need anything from the store
sorry i missed your call i was driving
that sounds good to me see you then
please check the file and tell me if something looks wrong
happy birthday hope you have a great day with your family
my phone is about to die so i will text you later
there is no way we can finish all of this before friday
could you help me figure out where the problem is coming from
i really appreciate everything you have done for us
just wanted to make sure you got my last message
the kids are still asleep so please be quiet when you come in
we are running a little late but should arrive soon
honestly i think the first option is better than the second one
"""
for spread in [0.2, 0.28, 0.36] {
    rng = RNG(s: 11)
    var words = 0, slips = 0, fixed = 0, fine = 0, broken = 0, right = 0
    var time = 0.0
    for _ in 0..<4 {
        for line in text.split(separator: "\n") {
            var previous: String?
            for word in line.split(separator: " ").map(String.init) {
                var typed = "", taps: [CGPoint] = []
                for c in word {
                    let k = TypingEngine.layout[c]!
                    let p = CGPoint(x: Double(k.x) + N(spread), y: Double(k.y) + N(spread))
                    let r = TypingEngine.letter(at: p, nearest: near(Double(p.x), Double(p.y)), odds: e.letterOdds(typed: typed, after: previous))
                    typed.append(r); taps.append(p)
                }
                let start = Date()
                let out = correct(typed, taps, previous)
                time += Date().timeIntervalSince(start)
                let got = out.lowercased() == (TypingEngine.fixes[word] ?? word).lowercased() || out == word
                words += 1; if got { right += 1 }
                if typed == word { fine += 1; if !got { broken += 1 } } else { slips += 1; if got { fixed += 1 } }
                previous = word
            }
        }
    }
    func pc(_ a: Int, _ b: Int) -> String { String(format: "%.1f%%", 100 * Double(a) / Double(b)) }
    print("spread", spread, "| words right", pc(right, words), "| slips repaired", pc(fixed, slips), "of", slips,
          "| good words damaged", pc(broken, fine), String(format: "| %.2f ms a word", time / Double(words) * 1000))
}
// Names and slang the list does not know should mostly be left as typed.
let odd = ["medin", "markovox", "groq", "lol", "brb", "yeet", "xfinity", "kubectl", "nvm", "idk", "tbh", "omw", "bruh", "sheesh", "finna"]
let changed = odd.filter { correct($0, $0.map { TypingEngine.layout[$0]! }, nil).lowercased() != $0 }
print("unfamiliar words changed:", changed.map { "\($0)>\(correct($0, $0.map { TypingEngine.layout[$0]! }, nil))" })

// Missed spaces: two neighbouring words run together, or with a bottom-row letter where the space was.
for slipped in [false, true] {
    rng = RNG(s: 4)
    var n = 0, fixed = 0, wrong = 0
    for line in text.split(separator: "\n") {
        let w = line.split(separator: " ").map(String.init)
        for i in stride(from: 0, to: w.count - 1, by: 2) {
            let extra = slipped ? String(Array("vbnm")[Int(U() * 4)]) : ""
            let typed = w[i] + extra + w[i + 1]
            var taps = typed.map { TypingEngine.layout[$0]! }
            if slipped { taps[w[i].count].y += 0.4 }
            let out = correct(typed, taps, i > 0 ? w[i - 1] : nil)
            let want = (TypingEngine.fixes[w[i]] ?? w[i]) + " " + (TypingEngine.fixes[w[i + 1]] ?? w[i + 1])
            n += 1
            if out.lowercased() == want.lowercased() { fixed += 1 } else if out != typed { wrong += 1 }
        }
    }
    print(slipped ? "letter for space:" : "missed space:", "repaired", fixed, "of", n, "| changed to something else", wrong)
}
let compounds = ["doorbell", "livestream", "bookshelf", "ringtone", "smartwatch", "carpool", "paycheck", "timesheet", "workflow", "setlist"]
print("compounds changed:", compounds.compactMap { w -> String? in
    let out = correct(w, w.map { TypingEngine.layout[$0]! }, nil); return out == w ? nil : "\(w)>\(out)" })
