import SwiftUI

/// The Dictate button's idle lines: six spaced strokes like the recording screen's, opening around the word
/// and fading out toward both ends.
struct DictateLines: View {
    var ink: Color
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scene

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || scene != .active)) { context in
            Canvas { canvas, size in
                let t = still ? 1.3 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400) * 0.42
                let unit = size.height / 60
                for i in [-3, -2, -1, 1, 2, 3] {
                    var path = Path()
                    for step in 0...110 {
                        let u = Double(step) / 110
                        let point = CGPoint(x: size.width * CGFloat(u), y: size.height / 2 + CGFloat(Self.height(u, line: i, t)) * unit)
                        if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    canvas.stroke(path, with: .color(ink.opacity(0.95 - 0.22 * Double(abs(i)))),
                                  style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0.05), .init(color: .black, location: 0.38),
                                     .init(color: .black, location: 0.62), .init(color: .clear, location: 0.95)],
                             startPoint: .leading, endPoint: .trailing))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Distance from the middle of a 60 point button.
    private static func height(_ u: Double, line i: Int, _ t: Double) -> Double {
        let k = Double(i) * 0.6 + 2, away = Double(abs(i))
        let gap = exp(-pow((u - 0.5) / 0.17, 2))
        let shape = sin(u * 9 + t * 2.6 + k * 0.75) * 0.6 + sin(u * 17 - t * 3.7 + k * 1.3) * 0.12
        let drift = pow(max(0, sin(.pi * u)), 0.9) * tanh(shape * 1.7) / tanh(1.7)
        return Double(i) * 6.2 + (i > 0 ? 1 : -1) * 9.5 * gap * (1 - 0.13 * (away - 1)) + 4.6 * (1 - 0.72 * gap) * drift
    }
}
