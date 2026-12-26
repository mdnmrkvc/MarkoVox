import Foundation
import Combine
import SwiftUI
import UIKit

@MainActor
final class KeyboardViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case starting
        case recording
        case transcribing
        case inserted(preview: String, latencyMs: Int)
        case error(message: String, recovery: RecoveryAction)
    }

    enum RecoveryAction: Equatable {
        case none
        case retry
        case openMicSetup
        case openAppSettings
        case openFallbackDictation
        case openKeyboardSetup
        case pasteKey
    }

    enum ServerStatus: Equatable {
        case unknown
        case connected(pingMs: Int)
        case unreachable
    }

    enum KeyboardPage: Equatable {
        case numbers
        case symbols
        case letters
    }

    enum ShiftState: Equatable {
        case off
        case shifted
        case capsLock
    }

    @Published var suggestions: [String] = []
    @Published var pendingFix: String?           // what space will put in place of the typed word
    private var tapLog: [(letter: Character, point: CGPoint)] = []   // where recent letters were tapped
    @Published var returnTitle: String?          // "search", "send"... nil shows the arrow
    @Published var extraKeys: [String] = []      // "@" and "." for email fields
    var autocapitalization: UITextAutocapitalizationType = .sentences
    /// How likely each letter is next; the key grid uses it for taps between two keys.
    private(set) var letterOdds: [Double]?
    private var refreshQueued = false
    private var barTimer: Task<Void, Never>?
    private var manualShift = false              // set by the person, so text changes must not undo it
    private var shiftHeld = false
    private var typedWhileHeld = false
    private var autoSpaced = false               // the last space came from picking a suggestion
    var allowsCorrection = true
    var onMoveCursor: ((Int) -> Void)?
    var onContextAfterCursor: (() -> String?)?
    private var pad: CursorPad?
    private var cursorActive = false
    private var charactersPerLine = 38

    private let engine = TypingEngine()
    private var lastCorrection: (typed: String, inserted: String)?
    private var lastSwipe: String?          // inserted by the latest swipe
    private var rejected: Set<String> = [] // swiped words just deleted; not offered again on the retry
    private var keepAsTyped: Set<String> = []
    private var lastSpaceAt = Date.distantPast
    @Published var phase: Phase = .idle
    @Published var page: KeyboardPage = .letters
    @Published var shiftState: ShiftState = .shifted
    @Published var hasFullAccess: Bool = false
    @Published var serverStatus: ServerStatus = .unknown
    @Published var waveformLevels: [CGFloat] = Array(repeating: 0.12, count: 18)
    @Published var voiceLevel: CGFloat = 0     // unsmoothed, for the lines
    @Published var elapsedSeconds: Int = 0
    @Published var canUndo: Bool = false
    @Published var lastLatencyMs: Int?
    @Published var mode: TranscriptionMode = SharedStore.shared.mode
    @Published var showNeedsInputSwitchKey: Bool = false

    private let recorder = WebViewAudioRecorder()
    private var streamSession: GroqSession?
    private var elapsedTimer: Timer?
    private var insertedResetTask: Task<Void, Never>?
    private var healthTask: Task<Void, Never>?
    private var lastHealthCheckAt: Date?
    private var recordingStartedAt: Date?
    private var lastInsertedCharCount: Int = 0
    private var rawLevelHistory: [CGFloat] = Array(repeating: 0.10, count: 18)
    private var activeRecordingToken = UUID()
    private var lastShiftTapAt: Date?

    // Callbacks provided by KeyboardViewController
    var onInsertText: ((String) -> Void)?
    var onDeleteBackward: ((Int) -> Void)?
    var onContextBeforeCursor: (() -> String?)?
    var onOpenURL: ((URL) -> Void)?
    var onAdvanceKeyboard: (() -> Void)?

    init() {
        configureRecorderCallbacks()
        if let url = Bundle.main.url(forResource: "words", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            engine.load(text)
        }
        if let url = Bundle.main.url(forResource: "bigrams", withExtension: "bin"),
           let data = try? Data(contentsOf: url, options: .mappedIfSafe) {
            engine.loadPairs(data)
        }
        let saved = UserDefaults.standard
        keepAsTyped = Set((saved.dictionary(forKey: "keptWords") as? [String: Int] ?? [:]).filter { $0.value >= 2 }.keys)
        engine.setPicked(saved.dictionary(forKey: "swipePicks") as? [String: Int] ?? [:])
        engine.habit = CGPoint(x: saved.double(forKey: "swipeHabitX"), y: saved.double(forKey: "swipeHabitY"))
        engine.addPersonalWords(SharedStore.shared.dictionary.flatMap { $0.replacement.split(separator: " ").map(String.init) })
    }

    /// Contact names and text shortcuts, so they are never "corrected".
    func addPersonalWords(_ words: [String]) { engine.addPersonalWords(words) }

    var isActivelyRecording: Bool {
        phase == .starting || phase == .recording
    }

    func attachRecorder(to hostView: UIView) {
        SharedStore.shared.reload()
        mode = SharedStore.shared.mode
        recorder.attach(to: hostView, prewarm: hasFullAccess && SharedStore.shared.prewarmWebView)
    }

    func handleAppear(hasFullAccess: Bool, needsInputModeSwitchKey: Bool) {
        self.hasFullAccess = hasFullAccess
        page = .letters
        manualShift = false
        shiftHeld = false
        self.showNeedsInputSwitchKey = needsInputModeSwitchKey
        SharedStore.shared.reload()
        self.mode = SharedStore.shared.mode
        updateAutoShift()

        if hasFullAccess && SharedStore.shared.prewarmWebView {
            recorder.prewarm()
        }

        // Check if user returned from companion-app fallback dictation
        if let handoffText = SharedStore.shared.consumePendingHandoffText() {
            insertTranscriptText(handoffText, latencyMs: 0)
        }

        if hasFullAccess {
            refreshHealthIfNeeded()
        }
    }

    func handleDisappear() {
        UserDefaults.standard.set(Double(engine.habit.x), forKey: "swipeHabitX")
        UserDefaults.standard.set(Double(engine.habit.y), forKey: "swipeHabitY")
        cancelRecording(silent: true)
    }

    func handleMemoryWarning() {
        if phase == .idle {
            recorder.teardown()
        }
    }

    func cycleMode() {
        HapticFeedback.keyTap()
        mode = mode.next
        SharedStore.shared.mode = mode
    }

    func selectMode(_ newMode: TranscriptionMode) {
        HapticFeedback.keyTap()
        mode = newMode
        SharedStore.shared.mode = newMode
    }

    func toggleDictation() {
        switch phase {
        case .starting:
            cancelRecording()
        case .recording:
            stopAndTranscribe()
        case .transcribing:
            break
        case .idle, .inserted, .error:
            startDictation()
        }
    }

    func startDictation() {
        guard hasFullAccess else {
            HapticFeedback.error()
            phase = .error(
                message: "Allow Full Access for MarkoVox",
                recovery: .openKeyboardSetup
            )
            return
        }

        guard phase == .idle || phase.isInsertedOrError else { return }

        insertedResetTask?.cancel()
        SharedStore.shared.reload()
        mode = SharedStore.shared.mode

        let token = UUID()
        activeRecordingToken = token
        elapsedSeconds = 0
        voiceLevel = 0
        recordingStartedAt = nil
        rawLevelHistory = Array(repeating: 0.08, count: 18)
        waveformLevels = rawLevelHistory
        phase = .starting
        // Light tap acknowledgement only; the real "start speaking" haptic fires
        // once the first live audio buffer actually arrives in onRecordingLive.
        HapticFeedback.keyTap()

        let store = SharedStore.shared
        guard store.offlineMode || !store.apiToken.isEmpty else {
            HapticFeedback.error()
            phase = .error(message: "Copy your key in MarkoVox, then paste", recovery: .pasteKey)
            return
        }

        streamSession = GroqSession(
            apiKey: store.apiToken,
            mode: mode,
            dictionary: store.dictionary,
            context: onContextBeforeCursor?().map { String($0.suffix(80)) },
            smartSpacing: store.smartSpacing,
            fixCorrections: store.fixCorrections,
            offline: store.offlineMode
        )

        recorder.startRecording()
    }

    func stopAndTranscribe() {
        guard phase == .recording || phase == .starting else { return }
        stopElapsedTimer()
        HapticFeedback.stopListening()

        let currentToken = activeRecordingToken
        let (pcmData, duration) = recorder.stopRecording()
        let activeSession = streamSession
        streamSession = nil

        guard pcmData.count >= 640 else {
            Task { await activeSession?.cancel() }
            phase = .error(message: "Too short, try again", recovery: .retry)
            scheduleIdleReset(after: 2.2)
            return
        }

        guard let activeSession else {
            phase = .idle
            return
        }
        phase = .transcribing
        let currentMode = mode

        Task {
            do {
                let response = try await activeSession.finish(fallbackPCM: pcmData)

                guard self.activeRecordingToken == currentToken else { return }

                let trimmed = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    self.phase = .error(message: "Didn't catch any speech", recovery: .retry)
                    self.scheduleIdleReset(after: 2.0)
                    return
                }

                var finalInsertion = response.text
                if SharedStore.shared.autoTrailingSpace && !finalInsertion.hasSuffix(" ") && !finalInsertion.hasSuffix("\n") {
                    finalInsertion += " "
                }

                let latency = Int(round(response.inferenceMs))
                self.lastLatencyMs = latency
                self.serverStatus = .connected(pingMs: latency)

                let record = DictationRecord(
                    text: trimmed,
                    rawText: response.rawText,
                    durationSeconds: max(duration, response.durationSeconds),
                    inferenceMs: response.inferenceMs,
                    mode: currentMode,
                    source: "Keyboard"
                )
                SharedStore.shared.appendHistory(record)
                self.insertTranscriptText(finalInsertion, latencyMs: latency)
            } catch let err as GroqError {
                guard self.activeRecordingToken == currentToken else { return }
                HapticFeedback.error()
                if case .unreachable = err { self.serverStatus = .unreachable }
                if case .offlineNotAllowed = err {
                    self.phase = .error(message: err.localizedDescription, recovery: .openAppSettings)
                } else if case .unauthorized = err {
                    self.phase = .error(message: err.localizedDescription, recovery: .openAppSettings)
                } else if case .silentMic = err {
                    self.recorder.teardown()
                    self.phase = .error(message: "The mic sent no sound", recovery: .openFallbackDictation)
                } else {
                    self.phase = .error(message: err.localizedDescription, recovery: .retry)
                }
            } catch {
                guard self.activeRecordingToken == currentToken else { return }
                HapticFeedback.error()
                self.phase = .error(message: error.localizedDescription, recovery: .retry)
            }
        }
    }

    func cancelRecording(silent: Bool = false) {
        activeRecordingToken = UUID()
        stopElapsedTimer()
        recorder.cancelRecording()
        let activeSession = streamSession
        streamSession = nil
        if let activeSession {
            Task { await activeSession.cancel() }
        }
        if !silent {
            HapticFeedback.keyTap()
        }
        phase = .idle
    }

    func undoLastInsertion() {
        guard canUndo, lastInsertedCharCount > 0 else { return }
        HapticFeedback.keyTap()
        onDeleteBackward?(lastInsertedCharCount)
        lastInsertedCharCount = 0
        canUndo = false
        if case .inserted = phase {
            phase = .idle
        }
    }

    // MARK: - Key Input

    private var before: String { onContextBeforeCursor?() ?? "" }

    /// The letters immediately before the cursor.
    private var currentWord: String {
        String(before.reversed().prefix(while: { $0.isLetter || $0 == "'" || $0 == "\u{2019}" }).reversed())
    }

    /// The finished word before the one being swiped, if it is in the same sentence.
    private var previousWord: String? { word(before: 0) }

    private func word(before skip: Int) -> String? {
        let text = before.dropLast(skip).reversed().drop(while: { $0 == " " })
        let word = String(text.prefix(while: { $0.isLetter || $0 == "'" || $0 == "\u{2019}" }).reversed())
        return word.isEmpty ? nil : word
    }

    private var correcting: Bool { allowsCorrection && SharedStore.shared.autoCorrect }

    private func startTyping() {
        if canUndo { canUndo = false }
        lastInsertedCharCount = 0
        if case .inserted = phase { phase = .idle }
        manualShift = false
        letterOdds = nil
        barTimer?.cancel()
    }

    private func setSuggestions(_ next: [String], fix: String? = nil) {
        if pendingFix != fix { pendingFix = fix }
        if suggestions != next { suggestions = next }
    }

    /// Runs after the letter is on screen, so typing never waits for it.
    private func refreshSuggestions() {
        guard !refreshQueued else { return }
        refreshQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshQueued = false
            guard self.lastSwipe == nil else { return }
            let word = self.currentWord
            let previous = self.word(before: word.count)
            self.letterOdds = self.allowsCorrection ? self.engine.letterOdds(typed: word, after: previous) : nil
            guard self.allowsCorrection else { return self.setSuggestions([]) }
            if !word.isEmpty {
                let fix = self.fix(for: word)
                var others = self.engine.suggestions(for: word, taps: self.taps(for: word), after: previous)
                if let fix { others = Array(([fix] + others.filter { $0 != fix }).prefix(2)) }
                self.setSuggestions(self.addingEmoji(for: word, to: [word] + others), fix: fix)
            } else {
                var next = previous.map { self.engine.nextWords(after: $0) } ?? []
                if next.isEmpty, !self.before.isEmpty { next = ["I", "the", "I'm"] }
                if self.shiftState != .off { next = next.map { $0.prefix(1).uppercased() + $0.dropFirst() } }
                if self.before.hasSuffix(" "), let previous { next = self.addingEmoji(for: previous, to: next) }
                self.setSuggestions(next)
                self.barTimer?.cancel()
                self.barTimer = Task { [weak self] in          // back to the dictation buttons after a pause
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    self?.setSuggestions([])
                }
            }
        }
    }

    /// Puts a matching emoji in the last of the three spots.
    private func addingEmoji(for word: String, to words: [String]) -> [String] {
        guard let emoji = EmojiWords.suggestion(for: word) else { return words }
        return Array(words.prefix(2)) + [emoji]
    }

    private func replace(_ count: Int, with text: String) {
        if count > 0 { onDeleteBackward?(count) }
        onInsertText?(text)
    }

    /// Where the fingers landed for this word, or nothing if it wasn't all tapped just now.
    private func taps(for word: String) -> [CGPoint] {
        let tail = tapLog.suffix(word.count)
        guard tail.count == word.count, String(tail.map(\.letter)) == word.lowercased() else { return [] }
        return tail.map(\.point)
    }

    /// What the word before the cursor should become when it is finished, or nil to leave it.
    private func fix(for word: String) -> String? {
        guard correcting, !word.isEmpty, !keepAsTyped.contains(word.lowercased()) else { return nil }
        // A capitalised word in the middle of a sentence is probably a name.
        let lead = before.dropLast(word.count).trimmingCharacters(in: .whitespaces)
        let startsSentence = lead.isEmpty || ".!?\n".contains(lead.last!)
        if word.first?.isUppercase == true && !startsSentence && word.count > 2 { return nil }
        guard let fixed = engine.correction(for: word, taps: taps(for: word),
                                            after: self.word(before: word.count)) else { return nil }
        // Don't replace a real word that simply isn't common enough to be in the list.
        if TypingEngine.fixes[word.lowercased()] == nil && isSpelledCorrectly(word.lowercased()) { return nil }
        return fixed
    }

    /// Fix the word just finished, before the space or punctuation goes in.
    private func autocorrect() {
        let word = currentWord
        guard let fixed = fix(for: word) else { return }
        replace(word.count, with: fixed)
        lastCorrection = (word, fixed)
    }

    private let checker = UITextChecker()

    private func isSpelledCorrectly(_ word: String) -> Bool {
        checker.rangeOfMisspelledWord(in: word, range: NSRange(location: 0, length: word.utf16.count),
                                      startingAt: 0, wrap: false, language: "en_US").location == NSNotFound
    }

    /// Feedback on the way down, like the system keyboard. The click follows the iPhone's own sound setting.
    func keyDown() {
        HapticFeedback.keyTap()
        UIDevice.current.playInputClick()
    }

    func insertCharacter(_ char: String, at point: CGPoint? = nil) {
        startTyping()
        if let point, let letter = char.first {
            tapLog.append((letter, point))
            if tapLog.count > 32 { tapLog.removeFirst() }
        }
        let letter = page == .letters && char.first?.isLetter == true
        rejected = []
        let output = letter && shiftState != .off ? char.uppercased() : char
        if letter, lastSwipe != nil, before.last?.isLetter == true {
            onInsertText?(" ")              // typing after a swiped word
        }
        lastSwipe = nil
        lastCorrection = nil
        if ".,!?;:)".contains(output) {
            autocorrect()
            if autoSpaced, ".,!?".contains(output), before.hasSuffix(" "),
               before.dropLast().last.map({ $0.isLetter || EmojiWords.isEmoji($0) }) == true { onDeleteBackward?(1) }
        }
        autoSpaced = false
        onInsertText?(output)
        if shiftHeld { typedWhileHeld = true }
        if letter, shiftState == .shifted, !shiftHeld, autocapitalization != .allCharacters { shiftState = .off }
        if char == "'", page != .letters { page = .letters }
        refreshSuggestions()
    }

    func insertSpace() {
        autoSpaced = false
        startTyping()
        rejected = []
        let ctx = before
        let quick = Date().timeIntervalSince(lastSpaceAt) < 0.6
        lastSpaceAt = Date()
        lastSwipe = nil
        if quick, ctx.hasSuffix(" "), let c = ctx.dropLast().last, c.isLetter || c.isNumber {
            replace(1, with: ". ")          // double space makes a full stop
            lastSpaceAt = .distantPast
            lastCorrection = nil
        } else {
            lastCorrection = nil
            autocorrect()
            onInsertText?(" ")
        }
        if page != .letters { page = .letters }
        refreshSuggestions()
        updateAutoShift()
    }

    func insertReturn() {
        autoSpaced = false
        startTyping()
        autocorrect()
        onInsertText?("\n")
        lastSwipe = nil
        lastCorrection = nil
        setSuggestions([])
        updateAutoShift()
    }

    /// A press of the backspace key: undoes an autocorrection or a whole swiped word first.
    func deleteKey() {
        autoSpaced = false
        startTyping()
        if let c = lastCorrection, before.hasSuffix(c.inserted + " ") {
            replace(c.inserted.count + 1, with: c.typed)
            keep(c.typed)
            lastCorrection = nil
            refreshSuggestions()
        } else if let word = lastSwipe, before.hasSuffix(word) {
            onDeleteBackward?(word.count)
            rejected.insert(word.trimmingCharacters(in: .whitespaces).lowercased())
            lastSwipe = nil
            setSuggestions([])
            updateAutoShift()
        } else {
            deleteOneBackward()
        }
    }

    func deleteOneBackward() {
        _ = tapLog.popLast()
        onDeleteBackward?(1)
        startTyping()
        lastSwipe = nil
        lastCorrection = nil
        refreshSuggestions()
        updateAutoShift()
    }

    func deleteWord() {
        let ctx = before
        let spaces = ctx.reversed().prefix(while: { $0 == " " }).count
        let word = ctx.dropLast(spaces).reversed().prefix(while: { $0 != " " && $0 != "\n" }).count
        onDeleteBackward?(max(1, spaces + word))
        tapLog = []
        startTyping()
        setSuggestions([])
        updateAutoShift()
    }

    // MARK: Space bar trackpad

    private func readAroundCursor() {
        pad = CursorPad(before: before, after: onContextAfterCursor?() ?? "", width: charactersPerLine)
    }

    func beginCursor(charactersPerLine width: Int) {
        lastSwipe = nil
        lastCorrection = nil
        tapLog = []
        setSuggestions([])
        charactersPerLine = width
        cursorActive = true
        readAroundCursor()
    }

    func endCursor() {
        cursorActive = false
        pad = nil
        updateAutoShift()
    }

    func moveCursor(_ steps: Int) { apply(pad?.sideways(steps)) }
    func moveCursorLine(down: Bool) { apply(pad?.line(down: down)) }

    private func apply(_ move: CursorPad.Move?) {
        guard let move else { return }
        if move.offset != 0 { onMoveCursor?(move.offset) }
        guard move.leavesText else { return }
        // Past the text iOS showed us: wait for it to catch up, then read again.
        pad = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            guard let self, self.cursorActive, self.pad == nil else { return }
            self.readAroundCursor()
        }
    }

    /// False when no word fits the path.
    @discardableResult func swiped(_ path: [CGPoint]) -> Bool {
        if lastSwipe != nil { rejected = [] }   // the last swipe was kept
        let found = engine.swipe(path, after: previousWord, avoiding: rejected)
        guard let first = found.first else { return false }
        tapLog = []
        HapticFeedback.keyTap()
        startTyping()
        lastCorrection = nil
        func cased(_ w: String) -> String {
            switch shiftState {
            case .off: return w
            case .shifted: return w.prefix(1).uppercased() + w.dropFirst()
            case .capsLock: return w.uppercased()
            }
        }
        let words = found.map(cased)
        let ctx = before
        let needsSpace = ctx.last.map { !$0.isWhitespace && !"([{\"'/-@#".contains($0) } ?? false
        let inserted = (needsSpace ? " " : "") + cased(first)
        onInsertText?(inserted)
        lastSwipe = inserted
        setSuggestions(addingEmoji(for: first, to: words))
        if shiftState == .shifted { shiftState = .off }
        return true
    }

    func chooseSuggestion(_ word: String) {
        let pendingBeforePick = pendingFix
        HapticFeedback.keyTap()
        startTyping()
        lastCorrection = nil
        if let swipedText = lastSwipe, before.hasSuffix(swipedText) {
            let inserted = (swipedText.hasPrefix(" ") ? " " : "") + word
            replace(swipedText.count, with: inserted)
            if inserted != swipedText, word.first.map(EmojiWords.isEmoji) != true {
                engine.learn(word)
                UserDefaults.standard.set(engine.picked, forKey: "swipePicks")
            }
            lastSwipe = inserted
            return
        }
        let typed = currentWord
        if word == typed, pendingBeforePick != nil { keep(typed) }
        replace(typed.count, with: word + " ")
        autoSpaced = true
        refreshSuggestions()
        updateAutoShift()
    }

    /// The person insisted on a word. Twice, and it is never corrected again, even after a restart.
    private func keep(_ word: String) {
        let lower = word.lowercased()
        keepAsTyped.insert(lower)
        let store = UserDefaults.standard
        var counts = store.dictionary(forKey: "keptWords") as? [String: Int] ?? [:]
        counts[lower, default: 0] += 1
        store.set(counts, forKey: "keptWords")
    }

    /// Shift works by tapping, or by holding it while typing with the other thumb.
    func shiftDown() {
        toggleShift()
        shiftHeld = true
        typedWhileHeld = false
    }

    func shiftUp() {
        shiftHeld = false
        if typedWhileHeld, shiftState == .shifted { shiftState = .off }
        typedWhileHeld = false
    }

    func toggleShift() {
        manualShift = true
        let now = Date()
        if let last = lastShiftTapAt, now.timeIntervalSince(last) < 0.32, shiftState != .capsLock {
            shiftState = .capsLock
            lastShiftTapAt = nil
            return
        }
        lastShiftTapAt = now
        switch shiftState {
        case .off:
            shiftState = .shifted
        case .shifted, .capsLock:
            shiftState = .off
        }
    }

    func switchPage(_ target: KeyboardPage) {
        page = target
        if target == .letters {
            updateAutoShift()
        }
    }

    func performRecovery(_ action: RecoveryAction) {
        switch action {
        case .none:
            phase = .idle
        case .retry:
            phase = .idle
            startDictation()
        case .openMicSetup:
            if let url = URL(string: "\(AppGroup.urlScheme)://setup-mic") {
                onOpenURL?(url)
            }
        case .openAppSettings:
            if let url = URL(string: "\(AppGroup.urlScheme)://settings") {
                onOpenURL?(url)
            }
        case .pasteKey:
            if let text = UIPasteboard.general.string, SharedStore.shared.applySetup(text) {
                HapticFeedback.inserted()
                phase = .idle
            } else {
                HapticFeedback.error()
                phase = .error(message: "No Groq key on the clipboard", recovery: .pasteKey)
            }
        case .openKeyboardSetup:
            if let url = URL(string: "\(AppGroup.urlScheme)://setup-keyboard") {
                onOpenURL?(url)
            }
        case .openFallbackDictation:
            if let url = URL(string: "\(AppGroup.urlScheme)://dictate") {
                onOpenURL?(url)
            }
        }
    }

    func openCompanionSettings() {
        HapticFeedback.keyTap()
        if let url = URL(string: "\(AppGroup.urlScheme)://settings") {
            onOpenURL?(url)
        }
    }

    // MARK: - Private

    func updateAutoShift() {
        guard shiftState != .capsLock, !manualShift, !shiftHeld else { return }
        let ctx = onContextBeforeCursor?() ?? ""
        let next: ShiftState
        if autocapitalization == .none {
            next = .off
        } else if autocapitalization == .allCharacters || (autocapitalization == .words && ctx.last?.isWhitespace == true) {
            next = .shifted
        } else if ctx.isEmpty || ctx.hasSuffix("\n") || ctx.hasSuffix(". ") || ctx.hasSuffix("! ") || ctx.hasSuffix("? ") {
            next = .shifted
        } else {
            next = .off
        }
        if shiftState != next { shiftState = next }
    }

    private func insertTranscriptText(_ text: String, latencyMs: Int) {
        lastSwipe = nil
        lastCorrection = nil
        setSuggestions([])
        onInsertText?(text)
        lastInsertedCharCount = text.count
        canUndo = true
        HapticFeedback.inserted()

        let preview = text.trimmingCharacters(in: .whitespacesAndNewlines)
        phase = .inserted(preview: preview, latencyMs: latencyMs)
        scheduleIdleReset(after: 2.5)
    }

    private func scheduleIdleReset(after seconds: Double) {
        insertedResetTask?.cancel()
        insertedResetTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            if case .inserted = self.phase {
                self.phase = .idle
            } else if case .error(_, let recovery) = self.phase, recovery == .retry {
                self.phase = .idle
            }
        }
    }

    private func configureRecorderCallbacks() {
        recorder.onRecordingLive = { [weak self] _ in
            guard let self else { return }
            if self.phase == .starting {
                self.phase = .recording
                self.recordingStartedAt = Date()
                self.startElapsedTimer()
                HapticFeedback.startListening()
            }
        }

        recorder.onPCMChunk = { [weak self] chunk, level in
            guard let self else { return }
            if self.phase == .starting {
                self.phase = .recording
                self.recordingStartedAt = Date()
                self.startElapsedTimer()
                HapticFeedback.startListening()
            }
            self.pushAudioLevel(CGFloat(level))
            if let session = self.streamSession {
                Task {
                    await session.appendPCMChunk(chunk)
                }
            }
        }

        recorder.onAudioLevel = { [weak self] level in
            self?.pushAudioLevel(CGFloat(level))
        }

        recorder.onError = { [weak self] err in
            guard let self else { return }
            self.stopElapsedTimer()
            let active = self.streamSession
            self.streamSession = nil
            if let active {
                Task { await active.cancel() }
            }
            HapticFeedback.error()
            switch err {
            case .permissionDenied:
                self.phase = .error(
                    message: "Allow the microphone in MarkoVox",
                    recovery: .openMicSetup
                )
            case .startTimedOut, .micUnavailable, .webViewNotAttached, .noSound:
                self.phase = .error(
                    message: err.localizedDescription,
                    recovery: .openFallbackDictation
                )
            }
        }
    }

    private func pushAudioLevel(_ level: CGFloat) {
        voiceLevel = level
        let clamped = max(0.08, min(1.0, level))
        var next = rawLevelHistory
        let mid = next.count / 2
        if mid > 1 {
            for i in stride(from: 0, to: mid - 1, by: 1) {
                next[i] = next[i + 1] * 0.92
            }
            for i in stride(from: next.count - 1, through: mid + 1, by: -1) {
                next[i] = next[i - 1] * 0.92
            }
        }
        let jitter = CGFloat.random(in: 0.88...1.12)
        next[mid - 1] = min(1.0, clamped * jitter)
        next[mid] = clamped
        rawLevelHistory = next
        waveformLevels = next
    }

    private func startElapsedTimer() {
        elapsedTimer?.invalidate()
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let started = self.recordingStartedAt else { return }
                self.elapsedSeconds = max(0, Int(Date().timeIntervalSince(started)))
            }
        }
    }

    private func stopElapsedTimer() {
        elapsedTimer?.invalidate()
        elapsedTimer = nil
    }

    private func refreshHealthIfNeeded() {
        if let last = lastHealthCheckAt, Date().timeIntervalSince(last) < 25 {
            return
        }
        lastHealthCheckAt = Date()
        healthTask?.cancel()
        let key = SharedStore.shared.apiToken
        guard !key.isEmpty, !SharedStore.shared.offlineMode else { return }
        healthTask = Task {
            do {
                let ms = try await GroqClient.checkKey(key)
                guard !Task.isCancelled else { return }
                self.serverStatus = .connected(pingMs: Int(ms.rounded()))
            } catch {
                guard !Task.isCancelled else { return }
                self.serverStatus = .unreachable
            }
        }
    }
}

private extension KeyboardViewModel.Phase {
    var isInsertedOrError: Bool {
        switch self {
        case .inserted, .error: return true
        default: return false
        }
    }
}
