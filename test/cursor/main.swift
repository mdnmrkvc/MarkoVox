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
print(bad == 0 ? "all pass" : "\(bad) failed")
