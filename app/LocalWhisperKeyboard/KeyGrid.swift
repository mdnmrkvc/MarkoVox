import SwiftUI
import UIKit

/// All keys live on one UIKit surface, so taps never get lost between keys and a
/// finger can slide across letters to swipe a word.
struct KeyGrid: UIViewRepresentable {
    let viewModel: KeyboardViewModel
    let page: KeyboardViewModel.KeyboardPage
    let shift: KeyboardViewModel.ShiftState
    let returnTitle: String?
    let extraKeys: [String]
    let showGlobe: Bool
    let globeAction: (UIButton, UIEvent) -> Void

    func makeUIView(context: Context) -> KeyGridView { KeyGridView() }

    func updateUIView(_ view: KeyGridView, context: Context) {
        view.viewModel = viewModel
        view.globeAction = globeAction
        view.configure(page: page, shift: shift, showGlobe: showGlobe, returnTitle: returnTitle, extraKeys: extraKeys)
    }
}

final class KeyCap: UIView {
    enum Kind: Equatable { case char(String), shift, delete, toLetters, toNumbers, toSymbols, globe, space, enter }
    let kind: Kind
    let label = UILabel()
    let icon = UIImageView()

    init(_ kind: Kind) {
        self.kind = kind
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        layer.cornerRadius = 9
        layer.cornerCurve = .continuous
        layer.shadowOpacity = 0.22
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 0.5
        layer.borderWidth = 0.5
        label.textAlignment = .center
        label.textColor = .label
        icon.contentMode = .center
        icon.tintColor = .label
        addSubview(label)
        addSubview(icon)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds
        icon.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 9).cgPath
    }

    /// Frosted look: translucent fill with a light edge.
    func paint(pressed: Bool, highlighted: Bool) {
        // A colour that follows light and dark by itself. The key's traits can still be
        // the old ones when this runs, which left unpressed keys wearing the dark fill.
        if highlighted {
            backgroundColor = pressed ? .secondaryLabel : .label
        } else {
            backgroundColor = UIColor { traits in
                let dark = traits.userInterfaceStyle == .dark
                if pressed { return UIColor(white: dark ? 1 : 0, alpha: dark ? 0.34 : 0.14) }
                return UIColor(white: 1, alpha: dark ? 0.13 : 0.82)
            }
        }
        label.textColor = highlighted ? .systemBackground : .label
        icon.tintColor = highlighted ? .systemBackground : .label
        paintEdge()
    }

    /// Layer colours don't follow light and dark, so this is redone when the key's own traits change.
    private func paintEdge() {
        layer.borderColor = UIColor(white: 1, alpha: traitCollection.userInterfaceStyle == .dark ? 0.10 : 0.6).cgColor
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        paintEdge()
    }
}

/// The enlarged letter above a pressed key, drawn as one shape with the key.
final class KeyBalloon: UIView {
    private let label = UILabel()
    private var shape: CAShapeLayer { layer as! CAShapeLayer }
    override class var layerClass: AnyClass { CAShapeLayer.self }

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 33, weight: .light)
        addSubview(label)
        layer.zPosition = 20
        layer.shadowOpacity = 0.25
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 3
    }

    required init?(coder: NSCoder) { fatalError() }

    static func fill(dark: Bool) -> UIColor { dark ? UIColor(white: 0.38, alpha: 1) : .white }

    /// How far above a key things can pop up: the grid starts about 45 points below the keyboard's top edge.
    static func rise(over key: CGRect) -> CGFloat { min(54, key.minY + 41) }

    func show(_ text: String?, over key: CGRect, in width: CGFloat, dark: Bool) {
        let rise = Self.rise(over: key)
        frame = CGRect(x: 0, y: key.minY - rise, width: width, height: key.height + rise)
        let k = CGRect(x: key.minX, y: rise, width: key.width, height: key.height)
        let left = max(1, k.minX - 12), right = min(width - 1, k.maxX + 12)
        let r: CGFloat = 12, q: CGFloat = 9, shoulder: CGFloat = rise - 12, neck: CGFloat = rise + 8
        let p = UIBezierPath()
        p.move(to: CGPoint(x: left + r, y: 0))
        p.addLine(to: CGPoint(x: right - r, y: 0))
        p.addArc(withCenter: CGPoint(x: right - r, y: r), radius: r, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        p.addLine(to: CGPoint(x: right, y: shoulder))
        p.addCurve(to: CGPoint(x: k.maxX, y: neck), controlPoint1: CGPoint(x: right, y: shoulder + 9), controlPoint2: CGPoint(x: k.maxX, y: neck - 9))
        p.addLine(to: CGPoint(x: k.maxX, y: k.maxY - q))
        p.addArc(withCenter: CGPoint(x: k.maxX - q, y: k.maxY - q), radius: q, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: k.minX + q, y: k.maxY))
        p.addArc(withCenter: CGPoint(x: k.minX + q, y: k.maxY - q), radius: q, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        p.addLine(to: CGPoint(x: k.minX, y: neck))
        p.addCurve(to: CGPoint(x: left, y: shoulder), controlPoint1: CGPoint(x: k.minX, y: neck - 9), controlPoint2: CGPoint(x: left, y: shoulder + 9))
        p.addLine(to: CGPoint(x: left, y: r))
        p.addArc(withCenter: CGPoint(x: left + r, y: r), radius: r, startAngle: .pi, endAngle: -.pi / 2, clockwise: true)
        p.close()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = p.cgPath
        shape.shadowPath = p.cgPath
        shape.fillColor = Self.fill(dark: dark).cgColor
        CATransaction.commit()
        label.text = text
        label.textColor = .label
        label.frame = CGRect(x: left, y: 0, width: right - left, height: rise - 4)
        isHidden = false
    }
}

/// Accents and other forms, shown when a key is held.
final class AlternatesView: UIView {
    private(set) var options: [String]
    private(set) var selected = 0
    private var labels: [UILabel] = []
    private let cell: CGFloat = 36

    init(_ list: [String], over key: CGRect, in width: CGFloat, dark: Bool) {
        // Open towards the side with room, with the plain letter over the finger.
        let total = cell * CGFloat(list.count), rise = KeyBalloon.rise(over: key)
        let opensRight = key.midX - cell / 2 + total <= width - 8
        options = opensRight ? list : list.reversed()
        super.init(frame: .zero)
        let x = opensRight ? key.midX - cell / 2 : key.midX + cell / 2 - total
        frame = CGRect(x: min(max(x, 6), width - total - 6) - 4, y: key.minY - rise, width: total + 8, height: rise - 4)
        isUserInteractionEnabled = false
        backgroundColor = KeyBalloon.fill(dark: dark)
        layer.cornerRadius = 13
        layer.cornerCurve = .continuous
        layer.zPosition = 21
        layer.shadowOpacity = 0.25
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 4
        for (i, text) in options.enumerated() {
            let l = UILabel(frame: CGRect(x: 4 + CGFloat(i) * cell, y: 4, width: cell, height: rise - 12))
            l.text = text
            l.textAlignment = .center
            l.font = .systemFont(ofSize: 24)
            l.layer.cornerRadius = 9
            l.layer.cornerCurve = .continuous
            l.clipsToBounds = true
            addSubview(l)
            labels.append(l)
        }
        select(opensRight ? 0 : options.count - 1)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Returns true when the choice changed.
    @discardableResult func select(at x: CGFloat) -> Bool {
        let i = min(max(Int(floor((x - frame.minX - 4) / cell)), 0), options.count - 1)
        guard i != selected else { return false }
        select(i)
        return true
    }

    private func select(_ i: Int) {
        selected = i
        for (j, l) in labels.enumerated() {
            l.backgroundColor = j == i ? .label : .clear
            l.textColor = j == i ? .systemBackground : .label
        }
    }
}

final class KeyGridView: UIView {
    static let alternates: [String: [String]] = [
        "a": ["à", "á", "â", "ä", "æ", "ã", "å"], "c": ["ç", "ć", "č"], "d": ["đ"], "e": ["è", "é", "ê", "ë", "ē"],
        "i": ["ì", "í", "î", "ï", "ī"], "l": ["ł"], "n": ["ñ", "ń"], "o": ["ò", "ó", "ô", "ö", "œ", "ø", "õ"],
        "s": ["š", "ś", "ß"], "u": ["ù", "ú", "û", "ü", "ū"], "y": ["ÿ"], "z": ["ž", "ź", "ż"],
        "-": ["–", "—", "•"], "/": ["\\"], "$": ["€", "£", "¥", "₩", "₽", "¢"], "&": ["§"], "\"": ["“", "”", "„", "«", "»"],
        ".": ["…"], "?": ["¿"], "!": ["¡"], "'": ["’", "‘", "`"], "0": ["°"], "%": ["‰"], "=": ["≠", "≈"],
    ]

    weak var viewModel: KeyboardViewModel?
    var globeAction: ((UIButton, UIEvent) -> Void)?

    private var rows: [[KeyCap]] = []
    private var keys: [KeyCap] { rows.flatMap { $0 } }
    private var page: KeyboardViewModel.KeyboardPage?
    private var shift: KeyboardViewModel.ShiftState = .off
    private var showGlobe = false
    private var globeButton: UIButton?
    private var returnTitle: String?
    private var extraKeys: [String] = []
    /// Average miss from the key centres, in key widths, learned while typing.
    private var habit = CGPoint(x: UserDefaults.standard.double(forKey: "tapHabitX"), y: UserDefaults.standard.double(forKey: "tapHabitY"))

    private struct Touch {
        var key: KeyCap
        let start: CGPoint
        let began: TimeInterval
        var hold: DispatchWorkItem?
        var alternates: AlternatesView?
        var balloon: KeyBalloon?
        var slidesFrom: KeyboardViewModel.KeyboardPage?     // began on 123/ABC/shift; may slide onto a key
        var slideKey: KeyCap?
        var path: [CGPoint]
        var swiping = false
        var committed = false
        var cursor: CGPoint? = nil          // last finger position while space is a trackpad
        var cursorTime: TimeInterval = 0
        var drag = CursorDrag()
    }
    private var touches: [ObjectIdentifier: Touch] = [:]
    private var deleteTimer: Timer?
    private var deleteCount = 0
    private var lastLetterAt: TimeInterval = 0       // when the latest tapped letter went down
    private var spareBalloons: [KeyBalloon] = []

    private let trail = SwipeTrail()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        // iOS drops touches on fully clear parts of a keyboard, so the gaps need a trace of colour.
        backgroundColor = UIColor(white: 0.5, alpha: 0.01)
        trail.zPosition = 10
        layer.addSublayer(trail)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(page: KeyboardViewModel.KeyboardPage, shift: KeyboardViewModel.ShiftState, showGlobe: Bool,
                   returnTitle: String?, extraKeys: [String]) {
        if page != self.page || showGlobe != self.showGlobe || returnTitle != self.returnTitle || extraKeys != self.extraKeys {
            self.returnTitle = returnTitle
            self.extraKeys = extraKeys
            self.page = page
            self.showGlobe = showGlobe
            self.shift = shift
            build()
        } else if shift != self.shift {
            self.shift = shift
            restyle()
        }
    }

    private func build() {
        keys.forEach { $0.removeFromSuperview() }
        globeButton?.removeFromSuperview()
        globeButton = nil

        func chars(_ s: [String]) -> [KeyCap] { s.map { KeyCap(.char($0)) } }
        func letters(_ s: String) -> [KeyCap] { chars(s.map(String.init)) }
        let punct = [".", ",", "?", "!", "'"]
        var bottom: [KeyCap] = []
        switch page ?? .letters {
        case .letters:
            rows = [letters("qwertyuiop"), letters("asdfghjkl"), [KeyCap(.shift)] + letters("zxcvbnm") + [KeyCap(.delete)]]
            bottom.append(KeyCap(.toNumbers))
        case .numbers:
            rows = [letters("1234567890"), chars(["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]),
                    [KeyCap(.toSymbols)] + chars(punct) + [KeyCap(.delete)]]
            bottom.append(KeyCap(.toLetters))
        case .symbols:
            rows = [chars(["[", "]", "{", "}", "#", "%", "^", "*", "+", "="]), chars(["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"]),
                    [KeyCap(.toNumbers)] + chars(punct) + [KeyCap(.delete)]]
            bottom.append(KeyCap(.toLetters))
        }
        if showGlobe { bottom.append(KeyCap(.globe)) }
        bottom += [KeyCap(.space)] + chars(page == .letters ? extraKeys : []) + [KeyCap(.enter)]
        rows.append(bottom)
        keys.forEach { insertSubview($0, at: 0) }

        if showGlobe, let cap = keys.first(where: { $0.kind == .globe }) {
            let button = UIButton(type: .custom)
            button.addTarget(self, action: #selector(globeTouched(_:with:)), for: .allTouchEvents)
            button.accessibilityLabel = "Next Keyboard"
            cap.isAccessibilityElement = false
            addSubview(button)
            globeButton = button
        }
        restyle()
        setNeedsLayout()
    }

    @objc private func globeTouched(_ sender: UIButton, with event: UIEvent) { globeAction?(sender, event) }

    private func symbol(_ name: String, _ size: CGFloat) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .medium))
    }

    private func restyle() {
        for key in keys {
            key.label.text = nil
            key.icon.image = nil
            var highlighted = false
            switch key.kind {
            case .char(let c):
                let text = (page == .letters && shift != .off) ? c.uppercased() : c
                key.label.text = text
                key.label.font = .systemFont(ofSize: 22)
                key.accessibilityLabel = text
            case .shift:
                key.icon.image = symbol(shift == .off ? "shift" : (shift == .capsLock ? "capslock.fill" : "shift.fill"), 17)
                key.accessibilityLabel = "Shift"
                highlighted = shift != .off
            case .delete:
                key.icon.image = symbol("delete.left", 18)
                key.accessibilityLabel = "Backspace"
            case .toLetters: key.label.text = "ABC"; key.accessibilityLabel = "Letters"
            case .toNumbers: key.label.text = "123"; key.accessibilityLabel = "Numbers"
            case .toSymbols: key.label.text = "#+="; key.accessibilityLabel = "Symbols"
            case .globe: key.icon.image = symbol("globe", 17)
            case .space: key.label.text = "space"; key.accessibilityLabel = "Space"
            case .enter:
                if let returnTitle {
                    key.label.text = returnTitle
                    highlighted = true
                } else {
                    key.icon.image = symbol("return.left", 17)
                }
                key.accessibilityLabel = returnTitle ?? "Return"
            }
            if case .char = key.kind {} else { key.label.font = .systemFont(ofSize: 16, weight: .medium) }
            key.paint(pressed: false, highlighted: highlighted)
        }
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        restyle()
    }

    // MARK: Layout

    private let inset = UIEdgeInsets(top: 0, left: 4, bottom: 1, right: 4)
    private var letterWidth: CGFloat { (bounds.width - inset.left - inset.right - 9 * 5) / 10 }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard rows.count == 4 else { return }
        let gap: CGFloat = 5, rowGap: CGFloat = 7
        let area = bounds.inset(by: inset)
        let h = (area.height - 3 * rowGap) / 4
        let w = letterWidth
        for (i, row) in rows.enumerated() {
            let y = area.minY + CGFloat(i) * (h + rowGap)
            var widths = row.map { _ in w }
            var gaps = row.map { _ in gap }
            var x: CGFloat = 0
            if i == 3 {
                widths = row.map { key in
                    switch key.kind {
                    case .space: return 0
                    case .enter: return w * 2.3
                    case .globe: return w * 1.15
                    case .char: return w
                    default: return w * (showGlobe ? 1.5 : 2.3)
                    }
                }
                let used = widths.reduce(0, +) + gap * CGFloat(row.count - 1)
                widths = zip(row, widths).map { $0.kind == .space ? area.width - used : $1 }
            } else if i == 2 {
                // Wide modifier keys at both ends, the rest centred.
                let inner = row.count - 2
                let innerW = page == .letters ? w : (w * 7 + gap * 6 - gap * CGFloat(inner - 1)) / CGFloat(inner)
                let side = (area.width - innerW * CGFloat(inner) - gap * CGFloat(inner - 1) - 2 * 11) / 2
                widths = [side] + Array(repeating: innerW, count: inner) + [side]
                gaps[0] = 11
                gaps[inner] = 11
            } else {
                x = (area.width - w * CGFloat(row.count) - gap * CGFloat(row.count - 1)) / 2
            }
            for (j, key) in row.enumerated() {
                key.frame = CGRect(x: area.minX + x, y: y, width: widths[j], height: h)
                x += widths[j] + gaps[j]
            }
        }
        if let cap = keys.first(where: { $0.kind == .globe }) { globeButton?.frame = cap.frame }
    }

    private func key(at point: CGPoint) -> KeyCap? {
        func distance(_ r: CGRect) -> CGFloat {
            hypot(max(r.minX - point.x, 0, point.x - r.maxX), max(r.minY - point.y, 0, point.y - r.maxY))
        }
        return keys.min { distance($0.frame) < distance($1.frame) }
    }

    // MARK: Touches

    private var dark: Bool { traitCollection.userInterfaceStyle == .dark }

    /// The key a tap means. Near the edge between two letters, the likelier one wins.
    private func target(at p: CGPoint) -> KeyCap? {
        guard let nearest = key(at: p), page == .letters, case .char(let c) = nearest.kind, let letter = c.first,
              TypingEngine.layout[letter] != nil else { return key(at: p) }
        let q = layoutPoint(p)
        let chosen = TypingEngine.letter(at: CGPoint(x: q.x - habit.x, y: q.y - habit.y), nearest: letter, odds: viewModel?.letterOdds)
        return chosen == letter ? nearest : keys.first { $0.kind == .char(String(chosen)) } ?? nearest
    }

    private func learnHabit(_ t: Touch) {
        guard page == .letters, case .char(let c) = t.key.kind, let k = c.first.flatMap({ TypingEngine.layout[$0] }) else { return }
        let q = layoutPoint(t.start)
        habit.x = min(0.15, max(-0.15, habit.x + (q.x - k.x - habit.x) * 0.01))
        habit.y = min(0.2, max(-0.2, habit.y + (q.y - k.y - habit.y) * 0.01))
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window == nil else { return }
        UserDefaults.standard.set(Double(habit.x), forKey: "tapHabitX")
        UserDefaults.standard.set(Double(habit.y), forKey: "tapHabitY")
        touches.values.forEach { $0.hold?.cancel(); $0.alternates?.removeFromSuperview(); $0.balloon?.isHidden = true }
        touches = [:]
        trail.clear()
        stopDeleteRepeat()
    }

    /// Show page and shift changes in the same frame as the touch.
    private func sync() {
        guard let viewModel else { return }
        configure(page: viewModel.page, shift: viewModel.shiftState, showGlobe: showGlobe, returnTitle: returnTitle, extraKeys: extraKeys)
        layoutIfNeeded()
    }

    private func isHighlighted(_ key: KeyCap) -> Bool {
        (key.kind == .shift && shift != .off) || (key.kind == .enter && returnTitle != nil)
    }

    private func press(_ key: KeyCap, _ id: ObjectIdentifier) {
        release(id)
        guard case .char = key.kind else {
            key.paint(pressed: true, highlighted: isHighlighted(key))
            return
        }
        let balloon = spareBalloons.popLast() ?? KeyBalloon()
        if balloon.superview == nil { addSubview(balloon) }
        balloon.show(key.label.text, over: key.frame, in: bounds.width, dark: dark)
        touches[id]?.balloon = balloon
    }

    /// Takes the pressed look off. The balloon lingers a moment so quick taps are still seen.
    private func release(_ id: ObjectIdentifier, linger: Bool = false) {
        guard let t = touches[id] else { return }
        t.key.paint(pressed: false, highlighted: isHighlighted(t.key))
        guard let balloon = t.balloon else { return }
        touches[id]?.balloon = nil
        let hide = { [weak self] in
            balloon.isHidden = true
            self?.spareBalloons.append(balloon)
        }
        if linger { DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: hide) } else { hide() }
    }

    private func commit(_ id: ObjectIdentifier) {
        guard let t = touches[id], !t.committed, !t.swiping else { return }
        touches[id]?.committed = true
        t.hold?.cancel()
        if let menu = t.alternates {
            viewModel?.insertCharacter(menu.options[menu.selected])
        } else {
            switch t.key.kind {
            case .char(let c):
                learnHabit(t)
                if page == .letters {
                    lastLetterAt = t.began
                    let q = layoutPoint(t.start)
                    viewModel?.insertCharacter(c, at: CGPoint(x: q.x - habit.x, y: q.y - habit.y))
                } else {
                    viewModel?.insertCharacter(c)
                }
            case .space:
                lastLetterAt = 0
                viewModel?.insertSpace()
            case .enter: viewModel?.insertReturn()
            default: break
            }
        }
        sync()
    }

    private func schedule(_ id: ObjectIdentifier, after delay: Double, _ action: @escaping () -> Void) {
        let work = DispatchWorkItem { [weak self] in
            guard let t = self?.touches[id], !t.committed, !t.swiping else { return }
            action()
        }
        touches[id]?.hold = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    override func touchesBegan(_ set: Set<UITouch>, with event: UIEvent?) {
        for touch in set.sorted(by: { $0.timestamp < $1.timestamp }) {
            let p = touch.location(in: self)
            // A new finger down finishes whatever the previous one was typing, keeping letters in order.
            for id in Array(touches.keys) { commit(id) }
            guard let key = target(at: p) else { continue }
            let id = ObjectIdentifier(touch)
            touches[id] = Touch(key: key, start: p, began: touch.timestamp, path: [p])
            viewModel?.keyDown()
            press(key, id)
            switch key.kind {
            case .shift:
                viewModel?.shiftDown()
                touches[id]?.committed = true
                touches[id]?.slidesFrom = .letters
                sync()
            case .toLetters, .toNumbers, .toSymbols:
                // Switches on the way down; slide onto a key and let go to type just that one.
                touches[id]?.committed = true
                touches[id]?.slidesFrom = page
                viewModel?.switchPage(key.kind == .toLetters ? .letters : (key.kind == .toNumbers ? .numbers : .symbols))
                sync()
            case .delete:
                touches[id]?.committed = true
                viewModel?.deleteKey()
                startDeleteRepeat()
                sync()
            case .space:
                let began = touch.timestamp
                schedule(id, after: 0.3) { [weak self] in
                    guard let self else { return }
                    self.startCursor(id, at: self.touches[id]?.path.last ?? p, time: began + 0.3)
                }
            case .char(let c):
                guard let more = Self.alternates[c] else { break }
                schedule(id, after: 0.45) { [weak self] in
                    guard let self else { return }
                    let upper = self.page == .letters && self.shift != .off
                    self.release(id)
                    let menu = AlternatesView(([c] + more).map { upper && $0 != "ß" ? $0.uppercased() : $0 },
                                              over: key.frame, in: self.bounds.width, dark: self.dark)
                    self.addSubview(menu)
                    self.touches[id]?.alternates = menu
                    HapticFeedback.keyTap()
                }
            default:
                break
            }
        }
    }

    override func touchesMoved(_ set: Set<UITouch>, with event: UIEvent?) {
        for touch in set {
            let id = ObjectIdentifier(touch)
            guard let t = touches[id] else { continue }
            let samples = event?.coalescedTouches(for: touch) ?? [touch]
            let fresh = samples.map { $0.location(in: self) }
            touches[id]?.path += fresh
            let p = touch.location(in: self)

            if let last = t.cursor {
                var drag = t.drag
                let move = drag.move(dx: p.x - last.x, dy: p.y - last.y, dt: touch.timestamp - t.cursorTime)
                touches[id]?.drag = drag
                touches[id]?.cursor = p
                touches[id]?.cursorTime = touch.timestamp
                for _ in 0..<abs(move.lines) { viewModel?.moveCursorLine(down: move.lines > 0) }
                if move.characters != 0 { viewModel?.moveCursor(move.characters) }
            } else if t.key.kind == .space, !t.committed, abs(p.x - t.start.x) > letterWidth * 1.2 {
                // Sliding along the space bar starts the trackpad without waiting.
                t.hold?.cancel()
                startCursor(id, at: p, time: touch.timestamp)
            } else if let menu = t.alternates {
                if menu.select(at: p.x) { HapticFeedback.keyTap() }
            } else if t.slidesFrom != nil {
                var over = key(at: p)
                if let k = over, case .char = k.kind {} else { over = nil }
                if hypot(p.x - t.start.x, p.y - t.start.y) < letterWidth * 0.7 { over = nil }
                if over !== t.slideKey {
                    touches[id]?.slideKey = over
                    if let over { press(over, id) } else { release(id) }
                }
            } else if t.swiping {
                trail.add(fresh)
            } else if !t.committed, case .char = t.key.kind {
                if page == .letters {
                    if startsOnLetter(t), isSwipe(t, to: p, at: touch.timestamp) {
                        t.hold?.cancel()
                        release(id)
                        touches[id]?.swiping = true
                        trail.clear()
                        trail.color = UIColor.label.resolvedColor(with: traitCollection)
                        trail.add(touches[id]?.path ?? [])      // from where the stroke began
                    }
                } else if let over = key(at: p), over !== t.key, case .char = over.kind,
                          !t.key.frame.insetBy(dx: -7, dy: -7).contains(p) {
                    // On the number and symbol pages, sliding changes which key is pressed.
                    t.hold?.cancel()
                    release(id)
                    touches[id]?.key = over
                    press(over, id)
                }
            }
        }
    }

    private func startsOnLetter(_ t: Touch) -> Bool {
        guard case .char(let c) = t.key.kind, let letter = c.first else { return false }
        return TypingEngine.layout[letter] != nil
    }

    /// A tap can skid a little; a swipe travels. Neighbouring letters ("we", "as") count once the
    /// finger is clearly on the next key and has been down longer than a quick tap.
    private func isSwipe(_ t: Touch, to p: CGPoint, at now: TimeInterval) -> Bool {
        let moved = hypot(p.x - t.start.x, p.y - t.start.y)
        // In the middle of tapping out a word, thumbs skid. It takes a clear stroke to mean a swipe.
        if t.began - lastLetterAt < 0.4 { return moved > letterWidth * 1.6 }
        if moved > letterWidth * 1.1 { return true }
        guard now - t.began > 0.07 else { return false }
        return moved > letterWidth * 0.8 || (moved > letterWidth * 0.6 && !t.key.frame.insetBy(dx: -5, dy: -8).contains(p))
    }

    override func touchesEnded(_ set: Set<UITouch>, with event: UIEvent?) { finish(set, cancelled: false) }
    override func touchesCancelled(_ set: Set<UITouch>, with event: UIEvent?) { finish(set, cancelled: true) }

    private func finish(_ set: Set<UITouch>, cancelled: Bool) {
        for touch in set {
            let id = ObjectIdentifier(touch)
            guard let t = touches[id] else { continue }
            t.hold?.cancel()
            if t.swiping {
                if cancelled { trail.clear() }       // otherwise it drains away by itself
                // A path that spells nothing was a skidding tap: keep its letter.
                if !cancelled, viewModel?.swiped(t.path.map(layoutPoint)) == false, case .char(let c) = t.key.kind {
                    viewModel?.insertCharacter(c)
                }
            } else if cancelled {
                // A system gesture took over: keep a letter, but never a stray space or return.
                if case .char = t.key.kind, t.alternates == nil { commit(id) }
            } else {
                commit(id)
            }
            release(id, linger: true)
            t.alternates?.removeFromSuperview()
            if t.cursor != nil {
                showLabels(true)
                viewModel?.endCursor()
            }
            if t.key.kind == .shift { viewModel?.shiftUp() }
            if t.key.kind == .delete { stopDeleteRepeat() }
            if let home = t.slidesFrom, let over = t.slideKey, case .char(let c) = over.kind, !cancelled {
                viewModel?.insertCharacter(c)
                if t.key.kind != .shift { viewModel?.switchPage(home) }
            }
            touches[id] = nil
            sync()
        }
    }

    private func startCursor(_ id: ObjectIdentifier, at p: CGPoint, time: TimeInterval) {
        touches[id]?.cursor = p
        touches[id]?.cursorTime = time
        touches[id]?.committed = true
        viewModel?.beginCursor(charactersPerLine: Int(bounds.width / 10.5))
        showLabels(false)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Keys go blank while the space bar is a trackpad.
    private func showLabels(_ visible: Bool) {
        UIView.animate(withDuration: 0.15) {
            for key in self.keys {
                key.label.alpha = visible ? 1 : 0
                key.icon.alpha = visible ? 1 : 0
            }
        }
    }

    /// Converts a point on screen into the key-width units the swipe decoder uses.
    private func layoutPoint(_ p: CGPoint) -> CGPoint {
        guard let first = rows.first?.first, let third = rows.dropFirst(2).first?.first else { return .zero }
        let pitch = letterWidth + 5
        let rowPitch = (third.frame.midY - first.frame.midY) / 2
        return CGPoint(x: (p.x - first.frame.midX) / pitch, y: (p.y - first.frame.midY) / rowPitch * 1.35)
    }

    private func startDeleteRepeat() {
        stopDeleteRepeat()
        deleteCount = 0
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.deleteCount += 1
                if self.deleteCount < 5 { return }                      // short pause before repeating
                if self.deleteCount < 25 {
                    self.viewModel?.keyDown()
                    self.viewModel?.deleteOneBackward()
                } else if self.deleteCount % 3 == 0 {
                    self.viewModel?.keyDown()
                    self.viewModel?.deleteWord()
                }
            }
        }
    }

    private func stopDeleteRepeat() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }
}
