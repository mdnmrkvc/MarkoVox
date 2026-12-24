import Foundation
struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; return x } }
var rng = RNG(s: 7)
func U() -> Double { Double.random(in: 0..<1, using: &rng) }
func N(_ s: Double) -> Double { s * (-2 * log(1 - U())).squareRoot() * cos(2 * .pi * U()) }
struct Level { let name: String; let jit, bias, smooth, wob: Double }
let levels = [Level(name: "neat", jit: 0.18, bias: 0.08, smooth: 0.05, wob: 0.03), Level(name: "medium", jit: 0.32, bias: 0.2, smooth: 0.09, wob: 0.06), Level(name: "sloppy", jit: 0.46, bias: 0.3, smooth: 0.13, wob: 0.1)]
func sim(_ w: String, _ L: Level, _ bias: (Double, Double), _ family: Int) -> [CGPoint]? {
    var k: [(Double, Double)] = []; var prev: Character = " "
    for c in w where c != "'" && c != prev { if let p = TypingEngine.layout[c] { k.append((Double(p.x), Double(p.y))); prev = c } }
    if k.count < 2 { return nil }
    var v = k.enumerated().map { (i, p) -> (Double, Double) in
        let e = (i == 0) ? 0.8 : (i == k.count - 1 ? 1.15 : 1.0)
        return (p.0 + bias.0 + N(L.jit * e), p.1 + bias.1 + N(L.jit * e)) }
    if family == 1, v.count > 2 { // lazy: middle letters pulled toward the chord
        for i in 1..<(v.count - 1) { let a = 0.6 * U() * L.jit; let m = ((v[i-1].0 + v[i+1].0) / 2, (v[i-1].1 + v[i+1].1) / 2)
            v[i] = (v[i].0 + a * (m.0 - v[i].0), v[i].1 + a * (m.1 - v[i].1)) } }
    var pts: [(Double, Double)] = []
    for i in 1..<v.count {
        let a = v[i-1], b = v[i], d = hypot(b.0 - a.0, b.1 - a.1), c = max(4, Int(d * 9))
        let bow = family == 1 ? N(0.12 * L.jit * 2) : 0
        for j in 0..<c { let t = Double(j) / Double(c), e = t * t * (3 - 2 * t), h = sin(.pi * e) * bow
            pts.append((a.0 + (b.0 - a.0) * e - (b.1 - a.1) * h, a.1 + (b.1 - a.1) * e + (b.0 - a.0) * h)) }
    }
    pts.append(v.last!)
    let passes = Int(L.smooth * 100)
    for _ in 0..<passes { var q = pts; if pts.count > 2 { for i in 1..<(pts.count - 1) { q[i] = ((pts[i-1].0 + 2 * pts[i].0 + pts[i+1].0) / 4, (pts[i-1].1 + 2 * pts[i].1 + pts[i+1].1) / 4) } }; pts = q }
    var wx = 0.0, wy = 0.0
    return pts.map { p in wx = 0.8 * wx + N(L.wob * 0.6); wy = 0.8 * wy + N(L.wob * 0.6); return CGPoint(x: p.0 + wx, y: p.1 + wy) }
}
let K = "app/LocalWhisperKeyboard/"
let list = try! String(contentsOfFile: K + "words.txt", encoding: .utf8)
let mode = CommandLine.arguments[1]
let e = TypingEngine(); var t0 = Date(); e.load(list); let tl = Date().timeIntervalSince(t0)
e.loadPairs(try! Data(contentsOf: URL(fileURLWithPath: K + "bigrams.bin")))
let old = OldEngine(); old.load(list)
let lines = try! String(contentsOfFile: mode == "fit" ? "train.txt" : "test.txt", encoding: .utf8).split(separator: "\n")
if mode == "fit" {
    for (li, s) in lines.enumerated() { let L = levels[li % 3]; let b = (N(L.bias), N(L.bias)); var p: String? = nil
        e.habit = CGPoint(x: b.0 * 0.6, y: b.1 * 0.6)
        for w in s.split(separator: " ").map(String.init) { defer { p = w }
            guard let path = sim(w, L, b, li % 2) else { continue }
            let m = e.matches(path, after: p)
            guard let hit = m.firstIndex(where: { e.words[$0.index] == w }) else { continue }
            print(hit, m.count); for x in m { print(x.features.map { String(format: "%.4f", $0) }.joined(separator: " ")) } } }
} else {
    print("load", tl)
    for L in levels { for fam in 0...1 { rng = RNG(s: 99); var n = 0, o1 = 0, n1 = 0, o3 = 0, n3 = 0, nc = 0; var time = 0.0, worst = 0.0; var bad: [String: Int] = [:]
        for chunk in stride(from: 0, to: 600, by: 60) { let b = (N(L.bias), N(L.bias)); e.habit = .zero
            for s in lines[chunk..<min(lines.count, chunk + 60)] { var p: String? = nil
                for w in s.split(separator: " ").map(String.init) { defer { p = w }
                    guard let path = sim(w, L, b, fam) else { continue }; n += 1
                    let want = (TypingEngine.fixes[w] ?? w).lowercased()
                    let a = old.swipe(path).map { $0.lowercased() }; if a.first == want { o1 += 1 }; if a.contains(want) { o3 += 1 }
                    let c0 = Date(); let r = e.swipe(path, after: p).map { $0.lowercased() }; let dt = Date().timeIntervalSince(c0); time += dt; worst = max(worst, dt)
                    if r.first == want { n1 += 1 } else { bad["\(w)>\(r.first ?? "-")", default: 0] += 1 }; if r.contains(want) { n3 += 1 }; _ = nc } } }
        nc = n; func f(_ x: Int) -> String { String(format: "%.1f", 100 * Double(x) / Double(n)) }
        print(L.name, "fam", fam, "n", n, "| old", f(o1), "top3", f(o3), "| new", f(n1), "top3", f(n3), String(format: "| %.2fms max %.1f", time / Double(n) * 1000, worst * 1000))
        if CommandLine.arguments.count > 2 { print(bad.sorted { $0.value > $1.value }.prefix(14).map { "\($0.key)x\($0.value)" }.joined(separator: " ")) } } }
}
