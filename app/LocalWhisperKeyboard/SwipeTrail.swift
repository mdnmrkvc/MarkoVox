import UIKit

/// The comet behind a swiping finger: thick and bright at the tip, thinning and fading to the tail.
/// Points age out, so the tail catches up when the finger slows and drains away when it lifts.
final class SwipeTrail: CALayer {
    private static let life: CFTimeInterval = 0.45      // how long a point stays
    private static let headWidth: CGFloat = 11

    private var points: [(at: CGPoint, time: CFTimeInterval)] = []
    private let bands: [CAShapeLayer] = (0..<14).map { _ in CAShapeLayer() }   // each a shade brighter
    private var link: CADisplayLink?
    var color: UIColor = .label

    override init() {
        super.init()
        bands.forEach { addSublayer($0) }
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    func add(_ new: [CGPoint]) {
        let now = CACurrentMediaTime()
        for p in new {
            if let last = points.last?.at, hypot(p.x - last.x, p.y - last.y) < 2.5 { continue }
            points.append((p, now))
        }
        if points.count > 90 { points.removeFirst(points.count - 90) }
        if link == nil, !points.isEmpty {
            let l = CADisplayLink(target: self, selector: #selector(step))
            l.add(to: .main, forMode: .common)
            link = l
        }
    }

    func clear() {
        points = []
        link?.invalidate()          // the link holds on to its target until then
        link = nil
        draw()
    }

    @objc private func step() {
        let oldest = CACurrentMediaTime() - Self.life
        points.removeFirst(points.prefix { $0.time < oldest }.count)
        if points.isEmpty { clear() } else { draw() }
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let n = points.count
        guard n > 1 else { bands.forEach { $0.path = nil }; return }

        // Both edges of a ribbon that widens towards the finger.
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0..<n {
            let a = points[max(0, i - 1)].at, b = points[min(n - 1, i + 1)].at, p = points[i].at
            let length = max(0.001, hypot(b.x - a.x, b.y - a.y))
            let u = CGFloat(i) / CGFloat(n - 1)
            let half = (1 + (Self.headWidth - 1) * u * u) / 2
            let nx = -(b.y - a.y) / length * half, ny = (b.x - a.x) / length * half
            left.append(CGPoint(x: p.x + nx, y: p.y + ny))
            right.append(CGPoint(x: p.x - nx, y: p.y - ny))
        }
        // Cut into bands that meet edge to edge, so the shades never double up into beads.
        for (k, band) in bands.enumerated() {
            let from = k * (n - 1) / bands.count, to = (k + 1) * (n - 1) / bands.count
            guard to > from else { band.path = nil; continue }
            let path = UIBezierPath()
            path.move(to: left[from])
            left[(from + 1)...to].forEach { path.addLine(to: $0) }
            if to == n - 1 {                // round the tip
                let tip = points[n - 1].at
                let start = atan2(left[to].y - tip.y, left[to].x - tip.x)
                path.addArc(withCenter: tip, radius: Self.headWidth / 2, startAngle: start, endAngle: start - .pi, clockwise: false)
            }
            right[from...to].reversed().forEach { path.addLine(to: $0) }
            path.close()
            let u = CGFloat(k + 1) / CGFloat(bands.count)
            band.fillColor = color.withAlphaComponent(0.08 + 0.72 * u * u).cgColor
            band.path = path.cgPath
        }
    }
}
