import SwiftUI
import UIKit

/// The dictate button. It opens across the bar while recording and holds the voice lines, the time and the stop mark.
struct DictateButton: View {
    enum Stage { case idle, starting, recording, transcribing }

    let stage: Stage
    let level: CGFloat
    let time: String
    /// Holds the lines still, so nothing moves above the keys while typing.
    let resting: Bool
    let fullWidth: CGFloat
    let height: CGFloat
    let fill: Color
    let ink: Color
    let shadow: Color
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button(action: action) {
            DictatePill(stage: stage, level: level, time: time, resting: resting, still: still,
                        fill: UIColor(fill), ink: UIColor(ink), shadow: UIColor(shadow))
                .frame(width: fullWidth, height: height)
                .contentShape(TrailingArea(width: stage == .idle ? ButtonWave.restingWidth(for: height) : fullWidth))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private var label: String {
        switch stage {
        case .idle: return "Start dictation"
        case .starting: return "Starting microphone"
        case .recording: return "Stop dictation"
        case .transcribing: return "Transcribing"
        }
    }
}

/// Drawn with Core Animation layers. iOS keeps those while the keyboard sleeps between uses;
/// a SwiftUI Canvas can come back empty, which made the button vanish.
private struct DictatePill: UIViewRepresentable {
    let stage: DictateButton.Stage
    let level: CGFloat
    let time: String
    let resting: Bool
    let still: Bool
    let fill: UIColor
    let ink: UIColor
    let shadow: UIColor

    func makeUIView(context: Context) -> DictatePillView { DictatePillView() }
    func updateUIView(_ view: DictatePillView, context: Context) { view.show(self) }
    static func dismantleUIView(_ view: DictatePillView, coordinator: ()) { view.stop() }

    final class DictatePillView: UIView {
        private let wave = ButtonWave()
        private let pill = CALayer(), under = CALayer(), stopMark = CALayer()
        private let lines = [CAShapeLayer(), CAShapeLayer(), CAShapeLayer()]
        private let clock = UILabel()
        private var state: DictatePill?
        private var link: CADisplayLink?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false        // the SwiftUI button around it takes the taps
            isAccessibilityElement = false
            backgroundColor = .clear
            layer.addSublayer(under)
            layer.addSublayer(pill)
            for i in [0, 2, 1] {
                lines[i].fillColor = nil
                lines[i].lineWidth = i == 1 ? 2 : 1.1
                lines[i].lineCap = .round
                lines[i].lineJoin = .round
                layer.addSublayer(lines[i])
            }
            stopMark.cornerRadius = 3.5
            stopMark.cornerCurve = .continuous
            stopMark.opacity = 0
            layer.addSublayer(stopMark)
            clock.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular)
            clock.textAlignment = .right
            clock.alpha = 0
            addSubview(clock)
        }

        required init?(coder: NSCoder) { nil }

        func show(_ next: DictatePill) {
            state = next
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            pill.backgroundColor = next.fill.cgColor
            under.backgroundColor = next.shadow.cgColor
            stopMark.backgroundColor = next.ink.cgColor
            lines.forEach { $0.strokeColor = next.ink.cgColor }
            CATransaction.commit()
            clock.textColor = next.ink.withAlphaComponent(0.7)
            if next.stage == .recording || next.stage == .starting { clock.text = next.time }
            run()
        }

        /// Draws once whatever happens, then moves while on screen.
        override func layoutSubviews() {
            super.layoutSubviews()
            draw()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { stop() } else { draw(); run() }
        }

        func stop() {
            link?.invalidate()
            link = nil
        }

        private var quiet: Bool {       // closed, and nothing should move
            guard let state else { return true }
            return state.stage == .idle && abs(wave.open) < 0.002 && (state.resting || state.still)
        }

        private func run() {
            guard window != nil, !quiet else { return }
            if link == nil {
                let new = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick))
                new.add(to: .main, forMode: .common)
                link = new
            }
            let idle = state?.stage == .idle && abs(wave.open) < 0.002
            link?.preferredFrameRateRange = idle ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
                                                 : CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        }

        private var wasIdle = true

        fileprivate func tick() {
            guard let state else { return }
            wave.step(to: Date(), voice: state.level, opening: state.stage != .idle, recording: state.stage == .recording, still: state.still)
            draw()
            if quiet { return stop() }
            let idle = state.stage == .idle && abs(wave.open) < 0.002
            if idle != wasIdle { wasIdle = idle; run() }
        }

        private func draw() {
            guard bounds.width > 0, bounds.height > 0 else { return }
            let h = bounds.height, grow = h / 32, w = wave.width(in: bounds.width, height: h), x = bounds.width - w, y: CGFloat = 0
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            pill.frame = CGRect(x: x, y: y, width: w, height: h)
            under.frame = pill.frame.offsetBy(dx: 0, dy: 1)
            pill.cornerRadius = h / 2
            under.cornerRadius = h / 2
            for i in 0...2 {
                let path = CGMutablePath()
                path.addLines(between: wave.points(line: i, width: w, height: h))
                lines[i].path = path
                lines[i].lineWidth = (i == 1 ? 2 : 1.1) * grow
                lines[i].frame = pill.frame
                lines[i].opacity = i == 1 ? 1 : 0.4 + 0.25 * Float(min(1, max(0, wave.loud * wave.open)))
            }
            let shown = wave.live * min(1, max(0, wave.open * 3 - 2))
            stopMark.cornerRadius = 3.5 * grow
            stopMark.frame = CGRect(x: bounds.width - 23 * grow, y: h / 2 - 5.5 * grow, width: 11 * grow, height: 11 * grow)
            stopMark.opacity = Float(shown)
            CATransaction.commit()
            if abs(clock.font.pointSize - 14 * grow) > 0.1 { clock.font = .monospacedDigitSystemFont(ofSize: 14 * grow, weight: .regular) }
            clock.frame = CGRect(x: bounds.width - 83 * grow, y: 0, width: 50 * grow, height: h)
            clock.alpha = shown
        }
    }

    /// Keeps the display link from holding on to the view.
    private final class Ticker: NSObject {
        weak var view: DictatePillView?
        init(_ view: DictatePillView) { self.view = view }
        @MainActor @objc func tick(_ link: CADisplayLink) {
            guard let view else { return link.invalidate() }
            view.tick()
        }
    }
}

/// Only the visible button takes taps, not the empty room it opens into.
private struct TrailingArea: Shape {
    let width: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.maxX - width - 4, y: rect.minY - 6, width: width + 14, height: rect.height + 12))
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
