import Foundation

/// Tracks the cursor while the space bar is a trackpad. iOS only lets a keyboard nudge the cursor by a
/// number of characters, so lines are worked out from the nearby text: exactly at line breaks, and by an
/// estimated width where a long paragraph wraps by itself.
struct CursorPad {
    private let text: [Character]
    private let rows: [Range<Int>]          // where the cursor can sit on each line
    private(set) var position: Int
    private var goal: Int?                  // column to return to after passing a shorter line

    init(before: String, after: String, width: Int) {
        let a = Array(before)
        text = a + Array(after)
        position = a.count
        var rows: [Range<Int>] = [], start = 0, space: Int?
        for i in 0..<text.count {
            if text[i].isNewline {
                rows.append(start..<i + 1); start = i + 1; space = nil
            } else {
                if i - start >= width, text[i] != " " {
                    let cut = space.map { $0 + 1 } ?? i
                    rows.append(start..<cut); start = cut; space = nil
                }
                if text[i] == " " { space = i }
            }
        }
        rows.append(start..<text.count + 1)
        self.rows = rows
    }

    /// Units to move the cursor by, and whether that runs past the text iOS showed us.
    typealias Move = (offset: Int, leavesText: Bool)

    private mutating func go(to target: Int) -> Move {
        let span = target > position ? text[position..<target] : text[target..<position]
        let units = span.reduce(0) { $0 + $1.utf16.count }
        let offset = target > position ? units : -units
        position = target
        return (offset, false)
    }

    mutating func sideways(_ steps: Int) -> Move {
        goal = nil
        let target = position + steps
        guard target >= 0, target <= text.count else {
            let edge = go(to: target < 0 ? 0 : text.count).offset
            return (edge + (target < 0 ? target : target - text.count), true)
        }
        return go(to: target)
    }

    mutating func line(down: Bool) -> Move {
        let row = rows.firstIndex { $0.contains(position) } ?? rows.count - 1
        let column = goal ?? position - rows[row].lowerBound
        let next = down ? row + 1 : row - 1
        guard rows.indices.contains(next) else {
            let edge = down ? text.count : 0
            return position == edge ? (down ? 1 : -1, true) : go(to: edge)
        }
        goal = column
        return go(to: min(rows[next].lowerBound + column, rows[next].upperBound - 1))
    }
}
