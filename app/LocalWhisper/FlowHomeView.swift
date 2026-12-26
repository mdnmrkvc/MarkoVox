import AVFoundation
import SwiftUI
import UIKit

@MainActor
struct FlowHomeView: View {
    @ObservedObject var router: AppRouter
    @ObservedObject private var store = SharedStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var micGranted = true
    @State private var keyboardInstalled = true
    @State private var keyProblem: String?

    private enum Phase { case idle, recording, working }
    @State private var phase: Phase = .idle
    @State private var startedAt = Date()
    @State private var note: String?
    @State private var motion = LineMotion()
    @State private var linesMoving = false
    @State private var listTop: CGFloat = 0
    @State private var rowsShown = 0
    @State private var copiedId: UUID?
    @State private var recorder = NativeAudioRecorder()
    @State private var session: GroqSession?

    var body: some View {
        NavigationStack(path: $router.homePath) {
            VStack(spacing: 0) {
                header
                if phase == .idle { setup }
                stage
                dictateButton
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .background(Mono.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppRouter.HomeScreen.self) { _ in HistoryView() }
        }
        .task {
            refreshLocalChecks()
            await checkKey()
            await askForMicIfNeeded()
        }
        .onChange(of: router.showSettings) { open in if !open { refreshLocalChecks() } }
        .onChange(of: router.shouldPromptMicPermission) { _ in Task { await askForMicIfNeeded() } }
        .onChange(of: store.apiToken) { _ in Task { await checkKey() } }
        .onChange(of: scenePhase) { scene in
            if scene == .active {
                refreshLocalChecks()
                Task { await checkKey() }
            } else if scene == .background, phase == .recording {
                recorder.cancelRecording()
                session = nil
                settle()
            }
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack {
            Text("MarkoVox").font(.title3.weight(.semibold))
            Spacer()
            Button { router.openSettings() } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 44, height: 44, alignment: .trailing)
            }
            .buttonStyle(RowStyle())
            .accessibilityLabel("Settings")
        }
        .frame(minHeight: 52)
    }

    /// Only shows what still needs doing.
    @ViewBuilder private var setup: some View {
        VStack(spacing: 0) {
            if let keyProblem {
                setupRow("Groq key", keyProblem, "Open") { router.openSettings(.key) }
            }
            if !micGranted {
                setupRow("Microphone", "Needed to record", "Allow") { Task { await requestMicrophone() } }
            }
            if !keyboardInstalled {
                setupRow("Keyboard", "Add MarkoVox and allow Full Access", "Settings") { openSystemSettings() }
            }
        }
    }

    private func setupRow(_ title: String, _ detail: String, _ button: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail).font(.footnote).foregroundStyle(Mono.quiet).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Text(button).fontWeight(.semibold)
            }
            .padding(.vertical, 10)
            .flatRow()
        }
        .buttonStyle(RowStyle())
    }

    private static let rowHeight: CGFloat = 51
    private var idle: Bool { phase == .idle }

    /// Styles and history at rest. While recording their text fades and the history's lines become the voice.
    private var stage: some View {
        VStack(alignment: .leading, spacing: 0) {
            styles.padding(.top, 20)
            recent.padding(.top, 24)
        }
        .opacity(idle ? 1 : 0)
        .allowsHitTesting(idle)
        .accessibilityHidden(!idle)
        .animation(.easeOut(duration: 0.28), value: idle)
        .overlay(lines.allowsHitTesting(false))
        .coordinateSpace(name: "stage")
        .onPreferenceChange(ListTop.self) { listTop = $0 }
        .frame(maxHeight: .infinity)
    }

    private var styles: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(TranscriptionMode.allCases) { mode in
                let selected = store.mode == mode
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { store.mode = mode }
                    HapticFeedback.keyTap()
                } label: {
                    Text(mode.title)
                        .font(.system(size: 32, weight: .bold))
                        .tracking(-0.6)
                        .foregroundStyle(Color.primary.opacity(selected ? 1 : 0.45))
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                }
                .buttonStyle(RowStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var recent: some View {
        GeometryReader { geo in
            let rows = min(store.history.count, 6, max(0, Int((geo.size.height - 44 - 12) / Self.rowHeight)))
            VStack(spacing: 0) {
                HStack {
                    Text(store.history.isEmpty ? "Your dictations show up here" : "Recent")
                    Spacer()
                    if !store.history.isEmpty {
                        Button { router.homePath = [.history] } label: {
                            Text("See all").frame(minHeight: 44)
                        }
                        .buttonStyle(RowStyle())
                    }
                }
                .font(.system(size: 14))
                .foregroundStyle(Mono.quiet)
                .frame(height: 44)

                ForEach(store.history.prefix(rows)) { record in
                    Button { copy(record) } label: {
                        HStack(spacing: 16) {
                            Text(record.text.replacingOccurrences(of: "\n", with: " "))
                                .font(.system(size: 16))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Text(copiedId == record.id ? "Copied" : record.createdAt.shortAge)
                                .font(.system(size: 13))
                                .foregroundStyle(Mono.quiet)
                                .fixedSize()
                        }
                        .frame(height: Self.rowHeight)
                    }
                    .buttonStyle(RowStyle())
                    .accessibilityHint("Copies the text")
                }
            }
            .preference(key: ListTop.self, value: geo.frame(in: .named("stage")).minY + 44)
            .onAppear { rowsShown = rows }
            .onChange(of: rows) { rowsShown = $0 }
        }
    }

    private struct ListTop: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    /// The hairlines between history rows. The same seven lines lift, spread and move while recording.
    private var lines: some View {
        TimelineView(.animation(paused: !linesMoving)) { context in
            Canvas { canvas, size in
                if linesMoving {
                    motion.murmur = phase == .working
                    motion.step(to: context.date, opening: phase != .idle, still: reduceMotion)
                }
                let p = motion.open
                for i in 0..<7 {
                    let away = abs(CGFloat(i) - 3)
                    let rest = listTop + CGFloat(min(i, rowsShown)) * Self.rowHeight
                    let lifted = size.height * (0.15 + 0.7 * CGFloat(i) / 6)
                    let y = rest + (lifted - rest) * p
                    let reach = p * (3 + 104 * motion.level * (1 - away * 0.17))
                    let faint: CGFloat = i <= rowsShown ? 0.14 : 0
                    let ink = faint + (1 - away * 0.17 - faint) * p
                    canvas.stroke(motion.path(line: i, y: y, height: reach, from: 0, width: size.width),
                                  with: .color(Color.primary.opacity(Double(ink))),
                                  style: StrokeStyle(lineWidth: 1 + 0.9 * p, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var dictateButton: some View {
        VStack(spacing: 10) {
            if let note, idle {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Mono.quiet)
                    .multilineTextAlignment(.center)
            }
            Button(action: toggle) {
                HStack(spacing: 11) {
                    switch phase {
                    case .idle:
                        VoiceMark(width: 30)
                        Text("Dictate")
                    case .recording:
                        RoundedRectangle(cornerRadius: 4, style: .continuous).frame(width: 14, height: 14)
                        Text("Stop")
                        Spacer()
                        Text(startedAt, style: .timer)
                            .fontWeight(.regular)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(Mono.quiet)
                    case .working:
                        Text("Transcribing")
                    }
                }
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(idle ? Mono.background : Color.primary)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(Capsule().fill(idle ? Color.primary : Mono.background))
                .overlay(Capsule().strokeBorder(Color.primary.opacity(phase == .working ? 0.3 : 1), lineWidth: 2))
            }
            .buttonStyle(PressStyle())
            .disabled(phase == .working)
            .animation(.easeOut(duration: 0.2), value: phase)
        }
    }

    private func copy(_ record: DictationRecord) {
        UIPasteboard.general.string = record.text
        HapticFeedback.keyTap()
        copiedId = record.id
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copiedId == record.id { copiedId = nil }
        }
    }

    // MARK: Checks

    private func refreshLocalChecks() {
        micGranted = AVAudioSession.sharedInstance().recordPermission == .granted
        keyboardInstalled = UITextInputMode.activeInputModes.contains { mode in
            (mode.value(forKey: "identifier") as? String)?.contains(AppGroup.keyboardBundleIdentifier) == true
        }
        // Offered until Done is tapped, so it survives iOS restarting the app during keyboard setup.
        if keyboardInstalled, !UserDefaults.standard.bool(forKey: "triedKeyboard"),
           !router.showSettings, !router.showFallbackDictation {
            router.showTryKeyboard = true
        }
    }

    private func checkKey() async {
        guard !store.apiToken.isEmpty else {
            keyProblem = "Add your key to start"
            return
        }
        do {
            _ = try await GroqClient.checkKey(store.apiToken)
            keyProblem = nil
        } catch {
            if !Task.isCancelled { keyProblem = error.localizedDescription }
        }
    }

    private func askForMicIfNeeded() async {
        guard router.shouldPromptMicPermission else { return }
        router.shouldPromptMicPermission = false
        await requestMicrophone()
    }

    private func requestMicrophone() async {
        let granted = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
        }
        micGranted = granted
        if !granted { openSystemSettings() }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    // MARK: Dictation

    private func toggle() {
        switch phase {
        case .idle: Task { await start() }
        case .recording: stop()
        case .working: break
        }
    }

    private func start() async {
        note = nil
        guard !store.apiToken.isEmpty else {
            router.openSettings(.key)
            return
        }
        if !micGranted {
            await requestMicrophone()
            guard micGranted else { return }
        }
        guard phase == .idle else { return }
        let next = GroqSession(apiKey: store.apiToken, mode: store.mode, dictionary: store.dictionary,
                               context: nil, smartSpacing: false, fixCorrections: store.fixCorrections)
        recorder.onPCMChunk = { chunk, value in
            motion.voice = CGFloat(value)
            Task { await next.appendPCMChunk(chunk) }
        }
        do {
            try recorder.startRecording()
            session = next
            startedAt = Date()
            motion.rest()
            linesMoving = true
            phase = .recording
            HapticFeedback.startListening()
        } catch {
            note = error.localizedDescription
            HapticFeedback.error()
        }
    }

    /// Back to rest; the lines keep moving just long enough to land.
    private func settle() {
        phase = .idle
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            guard phase == .idle else { return }
            linesMoving = false
            motion.rest()
        }
    }

    private func stop() {
        let (pcm, duration) = recorder.stopRecording()
        motion.voice = 0
        HapticFeedback.stopListening()
        guard let active = session, pcm.count >= 640 else {
            session = nil
            settle()
            note = "Too short, try again"
            return
        }
        session = nil
        phase = .working
        let mode = store.mode
        Task {
            defer { settle() }
            do {
                let response = try await active.finish(fallbackPCM: pcm)
                let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else {
                    note = "Didn't catch any speech"
                    return
                }
                let record = DictationRecord(
                    text: text, rawText: response.rawText,
                    durationSeconds: max(duration, response.durationSeconds),
                    inferenceMs: response.inferenceMs, mode: mode, source: "App")
                store.appendHistory(record)
                UIPasteboard.general.string = text
                HapticFeedback.inserted()
                copiedId = record.id
                Task {
                    try? await Task.sleep(for: .seconds(4))
                    if copiedId == record.id { copiedId = nil }
                }
            } catch {
                note = error.localizedDescription
                HapticFeedback.error()
            }
        }
    }
}

extension Date {
    /// "now", "5m", "3h", "2d"
    var shortAge: String {
        let s = max(0, Date().timeIntervalSince(self))
        if s < 60 { return "now" }
        if s < 3600 { return "\(Int(s / 60))m" }
        if s < 86400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86400))d"
    }
}
