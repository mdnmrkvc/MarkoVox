import Foundation
var bad = 0
/// A pretend text field: applies each offset and checks where the cursor lands.
func run(_ text: String, _ at: Int, _ moves: String, _ want: Int, width: Int = 38, _ name: String) {
    let c = Array(text); var p = CursorPad(before: String(c[..<at]), after: String(c[at...]), width: width)
    var real = String(c[..<at]).utf16.count
    for m in moves { let r: CursorPad.Move = m == "u" ? p.line(down: false) : m == "d" ? p.line(down: true) : p.sideways(m == "l" ? -1 : 1); real += r.offset }
    let w = want < 0 ? want : String(c[..<min(want, c.count)]).utf16.count
    if real != w { bad += 1; print("FAIL", name, "got", real, "want", w) }
}
let t = "hello there\nhi\nthird line here"          // lines start at 0, 12, 15
run(t, 23, "u", 14, "up lands at end of short line"); run(t, 23, "uu", 8, "column comes back"); run(t, 8, "dd", 23, "down down")
run(t, 8, "d", 14, "down to short line"); run(t, 3, "u", 0, "up on first line goes to start"); run(t, 20, "d", 30, "down on last goes to end")
run(t, 12, "l", 11, "left crosses the break"); run(t, 11, "r", 12, "right crosses the break"); run(t, 23, "ulu", 1, "sideways resets column")
run("a\n\nb", 3, "u", 2, "empty line"); run("a\n\nb", 3, "uu", 0, "past empty line")
run("one 😀 two\nthree four", 15, "u", 5, "emoji counted right"); run("", 0, "u", -1, "empty text tries one back")
let long = "the quick brown fox jumps over the lazy dog and then keeps going for a while"
run(long, 60, "u", 25, width: 38, "wrapped paragraph"); run(long, 60, "ud", 60, width: 38, "wrapped and back")
for _ in 0..<20000 { let n = Int.random(in: 0...60); let s = String((0..<n).map { _ in "ab c\n😀".randomElement()! }); let a = Array(s), k = Int.random(in: 0...a.count)
    var p = CursorPad(before: String(a[..<k]), after: String(a[k...]), width: 6); for _ in 0..<12 { let r = Bool.random() ? p.line(down: Bool.random()) : p.sideways(Int.random(in: -4...4)); if r.leavesText { break } } }
/// A finger moving at a steady speed, sampled 60 times a second.
func drag(_ dx: CGFloat, _ dy: CGFloat, seconds: Double) -> (Int, Int) {
    var d = CursorDrag(), c = 0, l = 0, n = Int(seconds * 60)
    for _ in 0..<n { let m = d.move(dx: dx / CGFloat(n), dy: dy / CGFloat(n), dt: 1.0 / 60); c += m.characters; l += m.lines }
    return (c, l)
}
func check(_ ok: Bool, _ name: String, _ got: (Int, Int)) { if !ok { bad += 1; print("FAIL", name, got) } }
var g = drag(86, 0, seconds: 1); check(g == (10, 0), "slow drag is one step per 8.5 points", g)
g = drag(-86, 0, seconds: 1); check(g == (-10, 0), "and the same leftwards", g)
g = drag(200, 0, seconds: 0.2); check(g.0 > 40, "a fast swipe goes farther", g)
g = drag(150, 30, seconds: 1); check(g.1 == 0, "a sloping sideways drag stays on its line", g)
g = drag(20, 100, seconds: 1); check(g.0 == 0 && g.1 >= 3, "a mostly vertical drag only changes line", g)
g = drag(2, 2, seconds: 0.1); check(g == (0, 0), "a twitch on lifting does nothing", g)
print(bad == 0 ? "all pass" : "\(bad) failed")
