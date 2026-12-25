import Foundation

/// Word list, typo correction and swipe decoding. Foundation only, so it can be tested off-device.
final class TypingEngine {
    private(set) var words: [String] = []      // most common first
    private var rank: [String: Int] = [:]
    private var plain: [String: String] = [:]  // "dont" -> "don't"
    private var buckets: [Int: [Int]] = [:]    // first/last letter -> word indices
    private var personal: Set<String> = []
    private var display: [String: String] = [:]        // names keep their capitals
    private var listed = 0                             // words from the list; personal ones follow
    private var baseIndex: [Int: Int] = [:]            // "i'm" -> "i"
    private var prefixes: [Substring: [String]] = [:]  // first two letters -> words, common first
    private var lengths: [Int: [(index: Int, letters: [UInt8])]] = [:]   // for several near misses at once

    /// Keys sit on a grid measured in key widths; this is also used for "near key" typos.
    static let layout: [Character: CGPoint] = {
        var map: [Character: CGPoint] = [:]
        for (row, (letters, offset)) in [("qwertyuiop", 0.0), ("asdfghjkl", 0.5), ("zxcvbnm", 1.5)].enumerated() {
            for (i, c) in letters.enumerated() { map[c] = CGPoint(x: offset + Double(i), y: Double(row) * 1.35) }
        }
        return map
    }()

    static let fixes: [String: String] = [
        "i": "I", "im": "I'm", "ive": "I've", "id": "I'd", "dont": "don't", "cant": "can't", "wont": "won't",
        "didnt": "didn't", "doesnt": "doesn't", "isnt": "isn't", "arent": "aren't", "wasnt": "wasn't",
        "couldnt": "couldn't", "shouldnt": "shouldn't", "wouldnt": "wouldn't", "thats": "that's", "whats": "what's",
        "theyre": "they're", "youre": "you're", "youve": "you've", "youll": "you'll", "hes": "he's", "shes": "she's",
        "theres": "there's", "heres": "here's", "havent": "haven't", "hasnt": "hasn't", "lets": "let's",
        "teh": "the", "hte": "the", "definately": "definitely", "adn": "and", "i'm": "I'm", "i've": "I've", "i'll": "I'll", "i'd": "I'd",
    ]

    func load(_ text: String) {
        words = text.split(separator: "\n").map(String.init)
        for (i, w) in words.enumerated() {
            rank[w] = i
            prefixes[w.prefix(1), default: []].append(w)
            if w.count > 1 { prefixes[w.prefix(2), default: []].append(w) }
            if i < 30_000, !w.contains("'") { lengths[w.utf8.count, default: []].append((i, Array(w.utf8))) }
            let letters = w.filter { $0 != "'" }
            if w.contains("'") { plain[letters] = plain[letters] ?? w }
            if let f = letters.first, let l = letters.last { buckets[Self.key(f, l), default: []].append(i) }
        }
        listed = words.count
        for (i, w) in words.enumerated() {
            guard let cut = w.firstIndex(of: "'") else { continue }
            let base = w.hasSuffix("n't") ? String(w.dropLast(3)) : String(w[..<cut])
            baseIndex[i] = rank[base]
        }
    }

    func addPersonalWords(_ list: [String]) {
        for w in list {
            let lower = w.lowercased()
            guard personal.insert(lower).inserted, lower.count > 1, lower.allSatisfy({ Self.layout[$0] != nil }) else { continue }
            if let r = rank[lower] {
                if r > 5000, w != lower { display[lower] = w }
            } else if let f = lower.first, let l = lower.last {
                words.append(lower)                    // names can be swiped too
                buckets[Self.key(f, l), default: []].append(words.count - 1)
                if w != lower { display[lower] = w }
            }
        }
    }

    private static func key(_ a: Character, _ b: Character) -> Int {
        Int(a.asciiValue ?? 0) * 128 + Int(b.asciiValue ?? 0)
    }

    func isKnown(_ word: String) -> Bool {
        let w = word.lowercased()
        return personal.contains(w) || (rank[w] ?? Int.max) < 30_000
    }

    /// Matches the capitalisation of what was typed.
    static func matchCase(_ word: String, like typed: String) -> String {
        if typed.count > 1, typed == typed.uppercased(), typed != typed.lowercased() { return word.uppercased() }
        if typed.first?.isUppercase == true { return word.prefix(1).uppercased() + word.dropFirst() }
        return word
    }

    // MARK: Typos

    private func near(_ a: Character, _ b: Character) -> Bool {
        guard let p = Self.layout[a], let q = Self.layout[b] else { return false }
        return hypot(p.x - q.x, p.y - q.y) < 1.7
    }

    /// Known words the typing could have meant, best first. Lower cost is better. `taps` is where each
    /// letter's finger landed, in `layout` units; `previous` is the word before.
    func candidates(_ typed: String, taps: [CGPoint] = [], after previous: String? = nil,
                    limit: Int = 3) -> [(word: String, cost: Double)] {
        let chars = Array(typed.lowercased())
        guard !chars.isEmpty, chars.count <= 24 else { return [] }
        let touched = taps.count == chars.count
        let context = previous.flatMap(contextIndex)
        var best: [String: Double] = [:]
        func consider(_ s: String, _ r: Int, _ penalty: Double) {
            let cost = penalty + 0.45 * (languageCost(r, after: context) - 2.4)
            if cost < best[s] ?? .infinity { best[s] = cost }
        }
        func consider(_ c: [Character], _ penalty: Double) {
            let s = String(c)
            if let r = rank[s] { consider(s, r, penalty) }
        }
        /// The price of meaning `a` with the tap that typed `chars[i]`.
        func slip(_ a: Character, _ i: Int) -> Double {
            guard touched, let want = Self.layout[a], let got = Self.layout[chars[i]] else {
                return near(a, chars[i]) ? 1.0 : 3.2
            }
            let t = taps[i]
            let further = pow(Double(t.x - want.x), 2) + pow(Double(t.y - want.y) / 1.35, 2)
                - pow(Double(t.x - got.x), 2) - pow(Double(t.y - got.y) / 1.35, 2)
            return min(3.2, 0.45 + max(0, further) * 1.1)     // cheap when the finger was on the line
        }
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz")
        for i in 0...chars.count {
            if i < chars.count {
                var d = chars; d.remove(at: i)                       // extra letter
                consider(d, (i > 0 && chars[i] == chars[i - 1]) ? 0.6 : 1.8)
                for a in alphabet where a != chars[i] {              // wrong letter
                    var s = chars; s[i] = a
                    consider(s, slip(a, i))
                }
            }
            if i + 1 < chars.count {
                var t = chars; t.swapAt(i, i + 1)                    // swapped letters
                consider(t, 0.9)
            }
            for a in alphabet {                                      // missed letter
                var n = chars; n.insert(a, at: i)
                consider(n, (i > 0 && chars[i - 1] == a) ? 0.3 : 1.6)
            }
        }
        // Several letters, each just off its key.
        let typedBytes = Array(typed.lowercased().utf8)
        if chars.count >= 4, typedBytes.count == chars.count {
            let allowed = chars.count >= 7 ? 3 : 2
            next: for entry in lengths[chars.count] ?? [] {
                var wrong = 0
                for i in 0..<chars.count where entry.letters[i] != typedBytes[i] {
                    wrong += 1
                    if wrong > allowed || !near(Character(UnicodeScalar(entry.letters[i])), chars[i]) { continue next }
                }
                guard wrong >= 2 else { continue }
                var penalty = 0.0
                for i in 0..<chars.count where entry.letters[i] != typedBytes[i] {
                    penalty += slip(Character(UnicodeScalar(entry.letters[i])), i)
                }
                consider(words[entry.index], entry.index, penalty)
            }
        }
        best[typed.lowercased()] = nil
        return best.sorted { $0.value < $1.value }.prefix(limit).map { ($0.key, $0.value) }
    }

    /// What to replace a finished word with, or nil to leave it alone.
    func correction(for typed: String, taps: [CGPoint] = [], after previous: String? = nil) -> String? {
        let lower = typed.lowercased()
        if let fixed = Self.fixes[lower] {
            let out = Self.matchCase(fixed, like: typed)
            return out == typed ? nil : out
        }
        if personal.contains(lower) || isKnown(lower) { return nil }
        if typed.dropFirst().contains(where: { $0.isUppercase }) { return nil }
        if let apostrophe = plain[lower] { return Self.matchCase(apostrophe, like: typed) }
        guard typed.count >= 2 else { return nil }
        let top = candidates(lower, taps: taps, after: previous, limit: 1).first
        // A clear single-word slip wins; otherwise see whether it is two words.
        if let top, top.cost < 3.5 { return Self.matchCase(top.word, like: typed) }
        if let two = split(lower, taps: taps) { return Self.matchCase(two, like: typed) }
        guard let top, top.cost < 5.0 else { return nil }
        return Self.matchCase(top.word, like: typed)
    }

    func suggestions(for typed: String, taps: [CGPoint] = [], after previous: String? = nil) -> [String] {
        let lower = typed.lowercased()
        var out: [String] = []
        if let fix = correction(for: typed, taps: taps, after: previous) { out.append(fix) }
        var completions = 0
        for w in prefixes[lower.prefix(2)] ?? [] where w.hasPrefix(lower) && w != lower {
            out.append(Self.matchCase(Self.fixes[w] ?? w, like: typed))
            completions += 1
            if completions == 3 { break }
        }
        out += candidates(lower, taps: taps, after: previous).map { Self.matchCase($0.word, like: typed) }
        var seen: Set<String> = [typed]
        return Array(out.filter { seen.insert($0).inserted }.prefix(2))
    }

    // MARK: Word pairs

    private var pairs: Data?

    func loadPairs(_ data: Data) {
        guard data.count > 4, Int(data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }) == words.count else { return }
        pairs = data
    }

    /// The word whose followers best predict what comes after `word` ("don't" behaves like "not").
    private func contextIndex(_ word: String) -> Int? {
        let w = word.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        if let cut = w.firstIndex(of: "'") {
            let tail = ["t": "not", "m": "am", "re": "are", "ve": "have", "ll": "will", "s": "is", "d": "would"]
            if let base = tail[String(w[w.index(after: cut)...])] { return rank[base] }
        }
        return rank[w]
    }

    /// -ln P(word | previous word), falling back to how common the word is by itself.
    private func languageCost(_ i: Int, after previous: Int?) -> Double {
        let r = i < listed ? Double(i) : 4000
        let alone = 0.09 / (r + 3)
        guard let previous, let pairs, i < listed else { return -log(alone) }
        var next = i
        if let base = baseIndex[i] { next = base }
        let found = pairCost(previous, next)
        guard let found else { return -log(0.4 * alone) }
        // A contraction shares its base word's followers, so scale by how common it is next to it.
        let share = next == i ? 1.0 : min(1, (Double(next) + 3) / (r + 3))
        return -log(0.6 * exp(-Double(found) / 20) * share + 0.4 * alone)
    }

    /// The stored cost of `next` following `previous`, if that pair has been seen.
    private func pairCost(_ previous: Int, _ next: Int) -> UInt8? {
        pairs?.withUnsafeBytes { raw in
            var lo = Int(raw.loadUnaligned(fromByteOffset: 4 + previous * 4, as: UInt32.self))
            var hi = Int(raw.loadUnaligned(fromByteOffset: 8 + previous * 4, as: UInt32.self))
            let start = 4 + (listed + 1) * 4
            let count = Int(raw.loadUnaligned(fromByteOffset: start - 4, as: UInt32.self))
            while lo < hi {
                let mid = (lo + hi) / 2
                let v = Int(raw.loadUnaligned(fromByteOffset: start + mid * 2, as: UInt16.self))
                if v == next { return raw[start + count * 2 + mid] }
                if v < next { lo = mid + 1 } else { hi = mid }
            }
            return nil
        }
    }

    /// Two words run together: the space was missed, or the thumb hit the letter above it instead.
    /// Only pairs that are really seen together, so compounds and names are not torn apart.
    func split(_ typed: String, taps: [CGPoint] = []) -> String? {
        let c = Array(typed.lowercased())
        guard c.count >= 4, c.count <= 24, c.allSatisfy({ Self.layout[$0] != nil }) else { return nil }
        var best: (text: String, cost: Int)?
        func consider(_ left: String, _ right: String, _ penalty: Int) {
            func common(_ w: String) -> Int? {
                guard w.count > 1 || w == "a" || w == "i", let r = rank[w] ?? plain[w].flatMap({ rank[$0] }), r < 5000 else { return nil }
                return r
            }
            guard common(left) != nil, common(right) != nil,
                  let p = contextIndex(Self.fixes[left] ?? left), let n = contextIndex(Self.fixes[right] ?? right),
                  let seen = pairCost(p, n), Int(seen) + penalty < best?.cost ?? 110 else { return }
            best = ((Self.fixes[left] ?? left) + " " + (Self.fixes[right] ?? right), Int(seen) + penalty)
        }
        for i in 1..<c.count {
            consider(String(c[..<i]), String(c[i...]), 0)
            // A letter from the bottom row, tapped low, was probably meant for the space bar.
            guard i < c.count - 1, "cvbnm".contains(c[i]) else { continue }
            if taps.count == c.count, taps[i].y < 2.7 { continue }
            consider(String(c[..<i]), String(c[(i + 1)...]), 20)
        }
        return best?.text
    }

    /// Most likely next words, for the bar after a space.
    func nextWords(after previous: String, limit: Int = 3) -> [String] {
        guard let pairs, let p = contextIndex(previous) else { return [] }
        var found: [(Int, UInt8)] = []
        pairs.withUnsafeBytes { raw in
            let lo = Int(raw.loadUnaligned(fromByteOffset: 4 + p * 4, as: UInt32.self))
            let hi = Int(raw.loadUnaligned(fromByteOffset: 8 + p * 4, as: UInt32.self))
            let start = 4 + (listed + 1) * 4
            let count = Int(raw.loadUnaligned(fromByteOffset: start - 4, as: UInt32.self))
            for k in lo..<hi {
                let w = Int(raw.loadUnaligned(fromByteOffset: start + k * 2, as: UInt16.self))
                if w < 4000, words[w].count > 1 || w < 25 { found.append((w, raw[start + count * 2 + k])) }
            }
        }
        return found.sorted { $0.1 < $1.1 }.prefix(limit).map { Self.fixes[words[$0.0]] ?? words[$0.0] }
    }

    // MARK: Key targets

    /// How likely each letter is to come next, or nil when the word so far is unfamiliar.
    func letterOdds(typed: String, after previous: String?) -> [Double]? {
        let lower = typed.lowercased()
        let list = lower.isEmpty ? words.prefix(3000) : (prefixes[lower.prefix(2)] ?? []).prefix(2500)
        let context = previous.flatMap(contextIndex)
        var odds = [Double](repeating: 0, count: 26), sum = 0.0
        for w in list where w.utf8.count > lower.utf8.count && w.hasPrefix(lower) {
            let c = Int(w.utf8[w.utf8.index(w.utf8.startIndex, offsetBy: lower.utf8.count)]) - 97
            guard c >= 0, c < 26, let r = rank[w] else { continue }
            let p = exp(-languageCost(r, after: context))
            odds[c] += p; sum += p
        }
        guard sum > 0 else { return nil }
        return odds.map { 0.97 * $0 / sum + 0.03 / 26 }
    }

    /// Which letter a tap means. The middle of a key always wins; near an edge, the likelier letter does.
    static func letter(at p: CGPoint, nearest: Character, odds: [Double]?) -> Character {
        guard let odds, let home = layout[nearest] else { return nearest }
        if abs(p.x - home.x) < 0.25, abs(p.y - home.y) < 0.36 { return nearest }
        func cost(_ c: Character, _ k: CGPoint) -> Double {
            let d = pow(Double(p.x - k.x), 2) + pow(Double(p.y - k.y), 2)
            return d / (2 * 0.34 * 0.34) - 0.5 * log(odds[Int(c.asciiValue!) - 97])
        }
        var best = nearest, lowest = cost(nearest, home)
        for (c, k) in layout where hypot(p.x - k.x, p.y - k.y) < 1 {
            let v = cost(c, k)
            if v < lowest { lowest = v; best = c }
        }
        return best
    }

    // MARK: Swipe

    private static let samples = 40
    private struct Pt { var x: Double, y: Double }
    private static let keyPoints: [Pt?] = {
        var out = [Pt?](repeating: nil, count: 128)
        for (c, p) in layout { out[Int(c.asciiValue!)] = Pt(x: Double(p.x), y: Double(p.y)) }
        return out
    }()

    /// Learned from use: how far this person's swipes sit from the key centres, and words they picked.
    var habit = CGPoint.zero
    private(set) var picked: [String: Int] = [:]

    func setPicked(_ saved: [String: Int]) { picked = saved }
    func learn(_ word: String) { picked[word.lowercased(), default: 0] = min(5, picked[word.lowercased(), default: 0] + 1) }

    private static func length(_ p: [Pt]) -> Double {
        var t = 0.0
        for i in 1..<max(1, p.count) { t += hypot(p[i].x - p[i - 1].x, p[i].y - p[i - 1].y) }
        return t
    }

    private static func resample(_ p: [Pt], length total: Double) -> [Pt] {
        guard p.count > 1, total > 0 else { return Array(repeating: p.first ?? Pt(x: 0, y: 0), count: samples) }
        var out: [Pt] = []
        out.reserveCapacity(samples)
        out.append(p[0])
        let step = total / Double(samples - 1)
        var travelled = 0.0, next = step
        for i in 1..<p.count {
            let a = p[i - 1], b = p[i]
            let d = hypot(b.x - a.x, b.y - a.y)
            while d > 0, travelled + d >= next, out.count < samples {
                let t = (next - travelled) / d
                out.append(Pt(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                next += step
            }
            travelled += d
        }
        while out.count < samples { out.append(p[p.count - 1]) }
        return out
    }

    struct Match { let index: Int; let features: [Double]; let dx: Double; let dy: Double }

    /// How to weigh, in order: overall shape, letters passed in order, path length, both ends,
    /// steady offset, corners, elastic shape, language. Fitted on simulated swipes over real sentences.
    static var weights: [Double] = [3.1, 1.15, 1.9, 1.55, 1.2, 1.4, 7.8, 0.93]

    /// Every plausible word for a path, with how well each aspect fits (lower is better).
    func matches(_ raw: [CGPoint], after previous: String?) -> [Match] {
        guard raw.count > 2 else { return [] }
        let path = raw.map { Pt(x: Double($0.x - habit.x), y: Double($0.y - habit.y)) }
        let start = path[0], end = path[path.count - 1]
        let total = Self.length(path), n = Self.samples
        let user = Self.resample(path, length: total)
        let before = previous.flatMap(contextIndex)

        // How sharply the finger turns at each sample; corners usually sit on a letter.
        var turn = [Double](repeating: 0, count: n)
        var turning = 0.0
        for i in 3..<(n - 3) {
            let ax = user[i].x - user[i - 3].x, ay = user[i].y - user[i - 3].y
            let bx = user[i + 3].x - user[i].x, by = user[i + 3].y - user[i].y
            let l = hypot(ax, ay) * hypot(bx, by)
            if l > 1e-6 { turn[i] = max(0, 1 - (ax * bx + ay * by) / l - 0.15) }
            turning += turn[i]
        }

        func close(_ p: Pt, _ radius: Double) -> [(Character, Double)] {
            Self.layout.compactMap { key in
                let d = hypot(Double(key.value.x) - p.x, Double(key.value.y) - p.y)
                return d < radius ? (key.key, d) : nil
            }
        }

        var rough: [(cost: Double, match: Match, shape: [Pt])] = []
        for (f, fd) in close(start, 1.7) {
            for (l, ld) in close(end, 1.9) {
                for i in buckets[Self.key(f, l)] ?? [] {
                    let keys = keyPath(i)
                    guard keys.count > 1 else { continue }
                    let ideal = Self.length(keys)
                    guard ideal < total * 1.45 + 1.2, ideal > total * 0.6 - 1.2 else { continue }
                    let shape = Self.resample(keys, length: ideal)
                    var mx = 0.0, my = 0.0
                    for k in 0..<n { mx += user[k].x - shape[k].x; my += user[k].y - shape[k].y }
                    mx /= Double(n); my /= Double(n)
                    let cut = min(1, 0.4 / max(hypot(mx, my), 1e-6))
                    let ox = mx * cut * 0.7, oy = my * cut * 0.7
                    var distance = 0.0
                    for k in 0..<n { distance += hypot(user[k].x - shape[k].x - ox, user[k].y - shape[k].y - oy) }
                    distance /= Double(n)
                    guard distance < 1.9 else { continue }

                    // Cheapest way to pass every letter in order.
                    var row = [Double](repeating: 0, count: n)
                    var near = [Double](repeating: .infinity, count: n)
                    for k in keys {
                        var lowest = Double.infinity
                        for j in 0..<n {
                            let dx = user[j].x - ox - k.x, dy = user[j].y - oy - k.y
                            let d = dx * dx + dy * dy
                            if d < near[j] { near[j] = d }
                            lowest = min(lowest, row[j])
                            row[j] = lowest + d
                        }
                    }
                    let miss = (row.min() ?? 0) / Double(keys.count)
                    var corner = 0.0
                    if turning > 0.3 {
                        for j in 0..<n { corner += turn[j] * min(near[j], 2) }
                        corner /= turning
                    }
                    var language = languageCost(i, after: before)
                    if !picked.isEmpty, let c = picked[words[i]] { language -= 0.6 * Double(c) }
                    let features = [distance, miss, abs(ideal - total) / (1 + 0.3 * total), fd * fd + ld * ld,
                                    hypot(mx, my), corner, 0, language]
                    var cost = 0.0
                    for k in 0..<8 { cost += Self.weights[k] * features[k] }
                    cost += Self.weights[6] * distance * 0.8
                    rough.append((cost, Match(index: i, features: features, dx: mx, dy: my), shape))
                }
            }
        }
        rough.sort { $0.cost < $1.cost }
        return rough.prefix(40).map { item in
            var f = item.match.features
            f[6] = Self.elastic(user, item.shape, item.match.dx * 0.5, item.match.dy * 0.5)
            return Match(index: item.match.index, features: f, dx: item.match.dx, dy: item.match.dy)
        }
    }

    /// Distance between two paths when one may run slightly ahead of the other (cut corners, wobbles).
    private static func elastic(_ a: [Pt], _ b: [Pt], _ ox: Double, _ oy: Double) -> Double {
        let n = a.count, band = 7
        var last = [Double](repeating: .infinity, count: n + 1), row = last
        last[0] = 0
        for i in 1...n {
            for j in 0...n { row[j] = .infinity }
            for j in max(1, i - band)...min(n, i + band) {
                let d = hypot(a[i - 1].x - ox - b[j - 1].x, a[i - 1].y - oy - b[j - 1].y)
                row[j] = d + min(last[j - 1], min(last[j], row[j - 1]))
            }
            swap(&last, &row)
        }
        return last[n] / Double(n)
    }

    private func keyPath(_ i: Int) -> [Pt] {
        var keys: [Pt] = []
        var previous: UInt8 = 0
        for c in words[i].utf8 where c != previous && c < 128 {
            if let p = Self.keyPoints[Int(c)] { keys.append(p); previous = c }
        }
        return keys
    }

    /// `path` is in the same key-width units as `layout`. Best guess first.
    func swipe(_ path: [CGPoint], after previous: String? = nil, avoiding: Set<String> = [], limit: Int = 3) -> [String] {
        let ranked = matches(path, after: previous).map { m -> (Match, Double) in
            (m, zip(m.features, Self.weights).reduce(0) { $0 + $1.0 * $1.1 })
        }.sorted { $0.1 < $1.1 }
        var out: [String] = []
        for (m, _) in ranked {
            let w = words[m.index]
            let shown = display[w] ?? Self.fixes[w] ?? w
            if avoiding.contains(shown.lowercased()) || out.contains(shown) { continue }
            if out.isEmpty, ranked.count == 1 || ranked[1].1 - ranked[0].1 > 2.5 {
                // A confident match shows where this person's finger really lands.
                habit.x = min(0.45, max(-0.45, habit.x + CGFloat(m.dx) * 0.04))
                habit.y = min(0.45, max(-0.45, habit.y + CGFloat(m.dy) * 0.04))
            }
            out.append(shown)
            if out.count == limit { break }
        }
        return out
    }
}
