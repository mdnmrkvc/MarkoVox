import AVFoundation
import SwiftUI
import UIKit

/// What the app can see about its own setup.
@MainActor
enum SetupCheck {
    static var micAllowed: Bool { AVAudioSession.sharedInstance().recordPermission == .granted }
    static var keyboardAdded: Bool { UITextInputMode.activeInputModes.contains(where: isMarkoVox) }

    static func isMarkoVox(_ mode: UITextInputMode) -> Bool {
        guard let id = mode.value(forKey: "identifier") as? String else { return false }
        if id.contains(AppGroup.keyboardBundleIdentifier) { return true }
        guard let own = Bundle.main.bundleIdentifier else { return false }      // some signing apps change the ID
        return id.hasPrefix(own + ".")
    }

    static func requestMic() async -> Bool {
        await withCheckedContinuation { next in
            AVAudioSession.sharedInstance().requestRecordPermission { next.resume(returning: $0) }
        }
    }

    static func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    /// The keyboard list in iPhone Settings. Apple has no official link to it, so this tries the ones
    /// iOS has used and ends at our own page if it refuses them all.
    static func openKeyboardSettings() {
        open(["settings-navigation://com.apple.Settings.General/Keyboard/KEYBOARDS",
              "App-prefs:General&path=Keyboard/KEYBOARDS",
              UIApplication.openSettingsURLString][...])
    }

    private static func open(_ links: ArraySlice<String>) {
        guard let first = links.first else { return }
        guard let url = URL(string: first) else { return open(links.dropFirst()) }
        UIApplication.shared.open(url, options: [:]) { opened in
            if !opened { Task { @MainActor in open(links.dropFirst()) } }
        }
    }
}

/// First-run setup. Each page unlocks the next once its step is really done.
@MainActor
struct SetupView: View {
    let finish: () -> Void
    @ObservedObject private var store = SharedStore.shared
    @Environment(\.scenePhase) private var scenePhase

    private enum Page: Int, CaseIterable { case welcome, key, mic, keyboard, tryIt }
    private enum KeyState: Equatable { case missing, checking, works, failed(String) }

    @State private var page: Page = .welcome
    @State private var drag: CGFloat = 0
    @State private var openedGroq = false
    @State private var key: KeyState = .missing
    @State private var micAllowed = SetupCheck.micAllowed
    @State private var micRefused = false
    @State private var keyboardAdded = SetupCheck.keyboardAdded
    @State private var openedSettings = false
    @State private var saysKeyboardAdded = false
    @State private var tried = ""
    @State private var triedWithMarkoVox = false
    @State private var canLeave = false

    private var done: Bool {
        switch page {
        case .welcome: return true
        case .key: return key == .works
        case .mic: return micAllowed
        case .keyboard: return keyboardAdded || saysKeyboardAdded
        case .tryIt: return triedWithMarkoVox
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            pages
            footer
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .background(Mono.background.ignoresSafeArea())
        .task { if !store.apiToken.isEmpty { await checkKey() } }
        .onChange(of: scenePhase) { if $0 == .active { refresh() } }
        .task(id: page) {
            guard page == .tryIt else { return }
            if !store.isAppGroupActive { copyKeyForKeyboard() }
            // Never trap anyone here if the network or a signing app gets in the way.
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled { canLeave = true }
        }
    }

    // MARK: Layout

    private var header: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(1..<Page.allCases.count, id: \.self) { i in
                    Capsule().fill(Color.primary.opacity(page.rawValue >= i ? 1 : 0.27)).frame(width: 26, height: 4)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(page.rawValue) of \(Page.allCases.count - 1)")
            HStack {
                Button { move(-1) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold))
                        .frame(width: 44, height: 44, alignment: .leading)
                }
                .buttonStyle(RowStyle())
                .accessibilityLabel("Back")
                Spacer()
            }
        }
        .opacity(page == .welcome ? 0 : 1)
        .allowsHitTesting(page != .welcome)
        .accessibilityHidden(page == .welcome)
        .padding(.horizontal, 24)
        .frame(height: 52)
    }

    private var pages: some View {
        GeometryReader { geo in
            let w = geo.size.width, top = max(90, geo.size.height * 0.36)
            ZStack(alignment: .topLeading) {
                SetupWaves(amplitude: 30 + 14 * CGFloat(page.rawValue))
                    .frame(width: w, height: top)
                    .opacity(page == .tryIt ? 0 : 1)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Page.allCases, id: \.self) { p in
                        VStack(alignment: .leading, spacing: 0) {
                            if p != .tryIt { Color.clear.frame(height: top) }
                            content(p)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 24)
                        .frame(width: w, height: geo.size.height, alignment: .topLeading)
                        .accessibilityHidden(p != page)
                    }
                }
                .offset(x: -CGFloat(page.rawValue) * w + drag)
            }
            .frame(width: w, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 14)
                    .onChanged { value in
                        let x = value.translation.width
                        let free = x > 0 ? page != .welcome : (done && page != .tryIt)
                        drag = free ? x : x * 0.18      // a locked page only gives a little
                    }
                    .onEnded { value in
                        let far = value.predictedEndTranslation.width
                        if far > w * 0.35 { move(-1) } else if far < -w * 0.35 { move(1) }
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { drag = 0 }
                    }
            )
        }
    }

    @ViewBuilder private func content(_ p: Page) -> some View {
        switch p {
        case .welcome:
            Text("MarkoVox").font(.system(size: 52, weight: .bold)).tracking(-1.4)
            Text("Talk, and it types.").font(.title2).padding(.top, 6)
            detail("Four quick steps, then it works anywhere.").padding(.top, 14)
        case .key:
            title("Get your Groq key")
            detail("Groq turns your speech into text. It’s free, and you don’t need a card.")
            steps(["Sign in to Groq", "Create a key and copy it", "Come back and paste it"], done: key == .works)
            Group {
                switch key {
                case .missing: EmptyView()
                case .checking: status("Your key", "Checking")
                case .works: status("Your key", "Works")
                case .failed(let why): detail(why)
                }
            }
            .padding(.top, 14)
        case .mic:
            title("Allow the microphone")
            detail(micRefused && !micAllowed ? "It’s turned off for MarkoVox. Turn on Microphone in iPhone Settings."
                                             : "MarkoVox listens only while you’re dictating.")
            HStack {
                Text("Microphone")
                Spacer()
                Text(micAllowed ? "On" : "Off").foregroundStyle(Mono.quiet)
            }
            .setupRow()
        case .keyboard:
            title("Add the keyboard")
            detail(openedSettings && !(keyboardAdded || saysKeyboardAdded)
                   ? "Not in the right place? In iPhone Settings, go to General, Keyboard, Keyboards."
                   : "Full Access lets the keyboard reach Groq. Your iPhone will show a warning, and that’s normal.")
            steps(["Add MarkoVox to the list", "Tap MarkoVox", "Turn on Allow Full Access"], done: keyboardAdded || saysKeyboardAdded)
        case .tryIt:
            title("Try it out").padding(.top, 8)
            detail(!tried.isEmpty && !triedWithMarkoVox
                   ? "That came from your other keyboard. Hold the globe key and pick MarkoVox."
                   : "Hold the globe key and pick MarkoVox. Then tap the white button and say something."
                     + (store.isAppGroupActive ? "" : " If it asks for your key, tap Paste."))
            TryField(text: $tried, active: page == .tryIt) { fromMarkoVox in
                if fromMarkoVox, !tried.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { triedWithMarkoVox = true }
            }
            .frame(height: 66)
            .overlay(alignment: .topLeading) {
                if tried.isEmpty {
                    Text("Your words show up here").font(.system(size: 22)).foregroundStyle(Mono.quiet)
                        .padding(.top, 8).allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary).frame(height: 2) }
            .padding(.top, 14)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 32, weight: .bold)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
    }

    private func detail(_ text: String) -> some View {
        Text(text).foregroundStyle(Mono.quiet).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
    }

    private func status(_ name: String, _ value: String) -> some View {
        HStack { Text(name); Spacer(); Text(value).foregroundStyle(Mono.quiet) }
    }

    private func steps(_ names: [String], done: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(names.enumerated()), id: \.offset) { i, name in
                HStack(spacing: 14) {
                    Text("\(i + 1)").foregroundStyle(Mono.quiet).frame(width: 14, alignment: .leading)
                    Text(name)
                    Spacer(minLength: 0)
                    if done { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).accessibilityLabel("Done") }
                }
                .setupRow()
            }
        }
        .padding(.top, 8)
    }

    // MARK: Buttons

    private var footer: some View {
        VStack(spacing: 4) {
            if let extra {
                Button(extra.title, action: extra.run)
                    .font(.system(size: 15))
                    .foregroundStyle(Mono.quiet)
                    .frame(minHeight: 44)
                    .buttonStyle(RowStyle())
            }
            Button(action: act) {
                Text(label)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Mono.background)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background(Capsule().fill(Color.primary))
            }
            .buttonStyle(PressStyle())
            .disabled(waiting)
            .opacity(waiting ? 0.3 : 1)
            .animation(.easeOut(duration: 0.2), value: waiting)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    private var waiting: Bool { (page == .key && key == .checking) || (page == .tryIt && !done) }

    private var label: String {
        switch page {
        case .welcome: return "Get started"
        case .key: return key == .checking ? "Checking" : done ? "Continue" : openedGroq ? "Paste key" : "Open Groq"
        case .mic: return done ? "Continue" : micRefused ? "Open Settings" : "Allow microphone"
        case .keyboard: return done ? "Continue" : "Open Settings"
        case .tryIt: return "Finish"
        }
    }

    /// The quiet second choice above the main button.
    private var extra: (title: String, run: () -> Void)? {
        guard !done else { return nil }
        switch page {
        case .key where key == .checking: return nil
        case .key where !openedGroq: return ("I already have a key", { openedGroq = true })
        case .key:
            if case .failed = key, !store.apiToken.isEmpty { return ("Check again", { Task { await checkKey() } }) }
            return ("Open Groq again", openGroq)
        case .keyboard where openedSettings: return ("I already did this", { saysKeyboardAdded = true })
        case .tryIt where canLeave: return ("Finish later", finish)
        default: return nil
        }
    }

    private func act() {
        HapticFeedback.keyTap()
        if done {
            if page == .tryIt { finish() } else { move(1) }
            return
        }
        switch page {
        case .key: openedGroq ? pasteKey() : openGroq()
        case .mic: Task { await allowMic() }
        case .keyboard:
            openedSettings = true
            SetupCheck.openKeyboardSettings()
        case .welcome, .tryIt: break
        }
    }

    private func move(_ by: Int) {
        guard by < 0 || done, let next = Page(rawValue: page.rawValue + by) else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { page = next }
    }

    // MARK: Steps

    private func openGroq() {
        openedGroq = true
        if let url = URL(string: "https://console.groq.com/keys") { UIApplication.shared.open(url) }
    }

    private func pasteKey() {
        guard let text = UIPasteboard.general.string, store.applySetup(text) else {
            HapticFeedback.error()
            key = .failed("No Groq key copied yet. It starts with gsk_.")
            return
        }
        Task { await checkKey() }
    }

    private func checkKey() async {
        key = .checking
        do {
            _ = try await GroqClient.checkKey(store.apiToken)
            key = .works
            HapticFeedback.inserted()
        } catch {
            openedGroq = true
            key = .failed(error.localizedDescription)
        }
    }

    private func allowMic() async {
        if AVAudioSession.sharedInstance().recordPermission == .denied {
            micRefused = true
            SetupCheck.openSystemSettings()
            return
        }
        micAllowed = await SetupCheck.requestMic()
        micRefused = !micAllowed
    }

    private func refresh() {
        micAllowed = SetupCheck.micAllowed
        keyboardAdded = SetupCheck.keyboardAdded
    }

    private func copyKeyForKeyboard() {
        UIPasteboard.general.setItems([["public.utf8-plain-text": store.setupString]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
    }
}

private extension View {
    func setupRow() -> some View {
        frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Mono.line).frame(height: 1) }
    }
}

/// The three button lines, wide. They grow with every finished step.
private struct SetupWaves: View {
    let amplitude: CGFloat
    @State private var eased = Eased()
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scene

    private final class Eased { var value: CGFloat?; var last: Date? }

    var body: some View {
        TimelineView(.animation(paused: still || scene != .active)) { context in
            Canvas { canvas, size in
                let dt = min(0.05, max(0, context.date.timeIntervalSince(eased.last ?? context.date)))
                eased.last = context.date
                let was = still ? amplitude : (eased.value ?? amplitude)
                let now = was + (amplitude - was) * CGFloat(1 - exp(-dt * 4))
                eased.value = now
                let t = still ? 1.4 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
                let tall = min(now, size.height / 2 - 4) * CGFloat(0.72 + 0.28 * (1 - cos(2 * .pi * t / 5.4)) / 2)
                for (scale, width, ink) in [(-0.45, 1.65, 0.5), (0.45, 1.65, 0.5), (1.0, 3.0, 1.0)] {
                    var path = Path()
                    for step in 0...120 {
                        let u = Double(step) / 120
                        let y = pow(max(0, sin(.pi * u)), 0.5) * sin(2 * .pi * (2.4 * u - t / 7.5)) * scale
                        let point = CGPoint(x: size.width * CGFloat(u), y: size.height / 2 + tall * CGFloat(y))
                        if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    canvas.stroke(path, with: .color(Color.primary.opacity(ink)),
                                  style: StrokeStyle(lineWidth: CGFloat(width), lineCap: .round, lineJoin: .round))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A text box that knows which keyboard typed into it.
private struct TryField: UIViewRepresentable {
    @Binding var text: String
    let active: Bool
    let typed: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .systemFont(ofSize: 22)
        view.backgroundColor = .clear
        view.textColor = .label
        view.tintColor = .label
        view.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.accessibilityLabel = "Try dictating here"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        guard active != context.coordinator.wasActive else { return }
        context.coordinator.wasActive = active
        if active {
            // Let the page finish sliding before the keyboard comes up.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak view, weak box = context.coordinator] in
                if box?.wasActive == true { view?.becomeFirstResponder() }
            }
        } else {
            view.resignFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: TryField
        var wasActive = false
        init(_ parent: TryField) { self.parent = parent }

        @MainActor func textViewDidChange(_ view: UITextView) {
            parent.text = view.text
            parent.typed(view.textInputMode.map(SetupCheck.isMarkoVox) ?? false)
        }
    }
}
