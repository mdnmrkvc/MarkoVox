import Foundation
import Combine

public enum AppGroup {
    public static let identifier: String = {
        if let value = Bundle.main.object(forInfoDictionaryKey: "LWAppGroupID") as? String,
           !value.isEmpty, !value.contains("$(") {
            return value
        }
        return "group.com.medin.MarkoVox"
    }()

    public static let keyboardBundleIdentifier: String = {
        if let value = Bundle.main.object(forInfoDictionaryKey: "LWKeyboardBundleID") as? String,
           !value.isEmpty, !value.contains("$(") {
            return value
        }
        return "LocalWhisper.Keyboard"
    }()

    public static let urlScheme = "markovox"
}

public enum TranscriptionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case formal
    case casual
    case veryCasual = "very_casual"

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = Self.fromLegacyRawValue(raw)
    }

    public static func fromLegacyRawValue(_ raw: String) -> TranscriptionMode {
        switch raw.lowercased() {
        case "formal", "clean", "notes", "raw":
            return .formal
        case "casual":
            return .casual
        case "very_casual", "verycasual":
            return .veryCasual
        default:
            return .formal
        }
    }

    public var title: String {
        switch self {
        case .formal: return "Formal"
        case .casual: return "Casual"
        case .veryCasual: return "lowercase"
        }
    }

    public var subtitle: String {
        switch self {
        case .formal: return "Full punctuation & casing, removes fillers, supports bullets"
        case .casual: return "Natural casing & commas, drops trailing period"
        case .veryCasual: return "All lowercase, keeps natural commas, no trailing period"
        }
    }

    public var shortHint: String {
        switch self {
        case .formal: return "Full punctuation"
        case .casual: return "No final period"
        case .veryCasual: return "No capitals, no period"
        }
    }

    public var symbolName: String {
        switch self {
        case .formal: return "sparkles"
        case .casual: return "bubble.left.fill"
        case .veryCasual: return "textformat.abc"
        }
    }

    public var next: TranscriptionMode {
        switch self {
        case .formal: return .casual
        case .casual: return .veryCasual
        case .veryCasual: return .formal
        }
    }
}

public struct DictionaryEntry: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var spoken: String
    public var replacement: String
    public var caseSensitive: Bool

    public init(
        id: String = UUID().uuidString.lowercased(),
        spoken: String,
        replacement: String,
        caseSensitive: Bool = false
    ) {
        self.id = id
        self.spoken = spoken
        self.replacement = replacement
        self.caseSensitive = caseSensitive
    }

    enum CodingKeys: String, CodingKey {
        case id
        case spoken
        case replacement
        case caseSensitive = "case_sensitive"
    }
}

public struct DictationRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var text: String
    public var rawText: String
    public var createdAt: Date
    public var durationSeconds: Double
    public var inferenceMs: Double
    public var mode: TranscriptionMode
    public var source: String

    public init(
        id: UUID = UUID(),
        text: String,
        rawText: String,
        createdAt: Date = Date(),
        durationSeconds: Double,
        inferenceMs: Double,
        mode: TranscriptionMode,
        source: String
    ) {
        self.id = id
        self.text = text
        self.rawText = rawText
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.inferenceMs = inferenceMs
        self.mode = mode
        self.source = source
    }
}

@MainActor
public final class SharedStore: ObservableObject {
    public static let shared = SharedStore()

    private enum Keys {
        static let apiToken = "pf.apiToken"
        static let mode = "pf.mode"
        static let smartSpacing = "pf.smartSpacing"
        static let autoCorrect = "pf.autoCorrect"
        static let didSwapStarters = "pf.didSwapStarters2"
        static let fixCorrections = "pf.fixCorrections"
        static let offlineMode = "pf.offlineMode"
        static let enableHaptics = "pf.enableHaptics"
        static let prewarmWebView = "pf.prewarmWebView"
        static let autoTrailingSpace = "pf.autoTrailingSpace"
        static let dictionary = "pf.dictionary"
        static let history = "pf.history"
        static let didSeedDefaults = "pf.didSeedDefaults"
        static let pendingHandoffText = "pf.pendingHandoffText"
        static let pendingHandoffTimestamp = "pf.pendingHandoffTimestamp"
        static let lastDiagnostic = "pf.lastDiagnostic"
    }

    private let defaults: UserDefaults
    public let isAppGroupActive: Bool

    @Published public var apiToken: String {
        didSet { defaults.set(apiToken, forKey: Keys.apiToken) }
    }

    @Published public var mode: TranscriptionMode {
        didSet { defaults.set(mode.rawValue, forKey: Keys.mode) }
    }

    @Published public var fixCorrections: Bool {
        didSet { defaults.set(fixCorrections, forKey: Keys.fixCorrections) }
    }

    /// Transcribe on the phone with Apple's models instead of Groq.
    @Published public var offlineMode: Bool {
        didSet { defaults.set(offlineMode, forKey: Keys.offlineMode) }
    }

    @Published public var autoCorrect: Bool {
        didSet { defaults.set(autoCorrect, forKey: Keys.autoCorrect) }
    }

    @Published public var smartSpacing: Bool {
        didSet { defaults.set(smartSpacing, forKey: Keys.smartSpacing) }
    }

    @Published public var enableHaptics: Bool {
        didSet { defaults.set(enableHaptics, forKey: Keys.enableHaptics) }
    }

    @Published public var prewarmWebView: Bool {
        didSet { defaults.set(prewarmWebView, forKey: Keys.prewarmWebView) }
    }

    @Published public var autoTrailingSpace: Bool {
        didSet { defaults.set(autoTrailingSpace, forKey: Keys.autoTrailingSpace) }
    }

    @Published public var dictionary: [DictionaryEntry] {
        didSet { saveCodable(dictionary, forKey: Keys.dictionary) }
    }

    @Published public var history: [DictationRecord] {
        didSet { saveCodable(history, forKey: Keys.history) }
    }

    @Published public var lastDiagnostic: String {
        didSet { defaults.set(lastDiagnostic, forKey: Keys.lastDiagnostic) }
    }

    private init() {
        if let suite = UserDefaults(suiteName: AppGroup.identifier) {
            self.defaults = suite
            self.isAppGroupActive = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier) != nil
        } else {
            self.defaults = .standard
            self.isAppGroupActive = false
        }

        self.apiToken = defaults.string(forKey: Keys.apiToken) ?? ""
        self.mode = TranscriptionMode.fromLegacyRawValue(defaults.string(forKey: Keys.mode) ?? "")
        self.fixCorrections = defaults.object(forKey: Keys.fixCorrections) as? Bool ?? true
        self.offlineMode = defaults.bool(forKey: Keys.offlineMode)
        self.autoCorrect = defaults.object(forKey: Keys.autoCorrect) as? Bool ?? true
        self.smartSpacing = defaults.object(forKey: Keys.smartSpacing) as? Bool ?? true
        self.enableHaptics = defaults.object(forKey: Keys.enableHaptics) as? Bool ?? true
        self.prewarmWebView = defaults.object(forKey: Keys.prewarmWebView) as? Bool ?? true
        self.autoTrailingSpace = defaults.object(forKey: Keys.autoTrailingSpace) as? Bool ?? false
        self.lastDiagnostic = defaults.string(forKey: Keys.lastDiagnostic) ?? ""

        let loadedDict: [DictionaryEntry] = Self.loadCodable(from: defaults, forKey: Keys.dictionary) ?? []
        let seededDefaults: [DictionaryEntry]?
        if loadedDict.isEmpty && !defaults.bool(forKey: Keys.didSeedDefaults) {
            let seeded = Self.starterWords
            self.dictionary = seeded
            seededDefaults = seeded
        } else {
            // Earlier builds started with other words; swap those out once, keep everything else.
            let old = ["whisper flow": "Wispr Flow", "whisperflow": "Wispr Flow", "medine": "Medin", "markovich": "Markovic"]
            let kept = loadedDict.filter { old[$0.spoken] != $0.replacement }
            if !defaults.bool(forKey: Keys.didSwapStarters), kept.count < loadedDict.count {
                let mine = Self.starterWords.filter { word in !kept.contains { $0.replacement == word.replacement } }
                self.dictionary = mine + kept
                seededDefaults = mine + kept
            } else {
                self.dictionary = loadedDict
                seededDefaults = nil
            }
        }

        self.history = Self.loadCodable(from: defaults, forKey: Keys.history) ?? []

        if let seededDefaults {
            defaults.set(true, forKey: Keys.didSeedDefaults)
            saveCodable(seededDefaults, forKey: Keys.dictionary)
        }
        defaults.set(true, forKey: Keys.didSwapStarters)
    }

    public func reload() {
        defaults.synchronize()
        apiToken = defaults.string(forKey: Keys.apiToken) ?? ""
        mode = TranscriptionMode.fromLegacyRawValue(defaults.string(forKey: Keys.mode) ?? "")
        fixCorrections = defaults.object(forKey: Keys.fixCorrections) as? Bool ?? true
        offlineMode = defaults.bool(forKey: Keys.offlineMode)
        autoCorrect = defaults.object(forKey: Keys.autoCorrect) as? Bool ?? true
        smartSpacing = defaults.object(forKey: Keys.smartSpacing) as? Bool ?? true
        enableHaptics = defaults.object(forKey: Keys.enableHaptics) as? Bool ?? true
        prewarmWebView = defaults.object(forKey: Keys.prewarmWebView) as? Bool ?? true
        autoTrailingSpace = defaults.object(forKey: Keys.autoTrailingSpace) as? Bool ?? false
        lastDiagnostic = defaults.string(forKey: Keys.lastDiagnostic) ?? ""
        if let loadedDict: [DictionaryEntry] = Self.loadCodable(from: defaults, forKey: Keys.dictionary) {
            dictionary = loadedDict
        }
        if let loadedHistory: [DictationRecord] = Self.loadCodable(from: defaults, forKey: Keys.history) {
            history = loadedHistory
        }
    }

    private static let setupPrefix = "lwsetup:"

    /// What the dictionary starts with.
    private static var starterWords: [DictionaryEntry] {
        [
            DictionaryEntry(spoken: "grok", replacement: "Groq"),
            DictionaryEntry(spoken: "marco vox", replacement: "MarkoVox"),
        ]
    }

    /// Fallback for re-signed installs where the app and keyboard can't share storage.
    public var setupString: String { Self.setupPrefix + apiToken }

    @discardableResult
    public func applySetup(_ string: String) -> Bool {
        var key = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.hasPrefix(Self.setupPrefix) { key.removeFirst(Self.setupPrefix.count) }
        guard key.hasPrefix("gsk_") else { return false }
        apiToken = key
        return true
    }

    public func appendHistory(_ record: DictationRecord) {
        var next = history
        next.insert(record, at: 0)
        if next.count > 100 {
            next = Array(next.prefix(100))
        }
        history = next
    }

    public func deleteHistory(at offsets: IndexSet) {
        var next = history
        for index in offsets.sorted(by: >) {
            if next.indices.contains(index) {
                next.remove(at: index)
            }
        }
        history = next
    }

    public func clearHistory() {
        history = []
    }

    public func setPendingHandoffText(_ text: String) {
        defaults.set(text, forKey: Keys.pendingHandoffText)
        defaults.set(Date().timeIntervalSince1970, forKey: Keys.pendingHandoffTimestamp)
        defaults.synchronize()
    }

    public func consumePendingHandoffText(maxAgeSeconds: TimeInterval = 90) -> String? {
        defaults.synchronize()
        guard let text = defaults.string(forKey: Keys.pendingHandoffText), !text.isEmpty else {
            return nil
        }
        let ts = defaults.double(forKey: Keys.pendingHandoffTimestamp)
        defaults.removeObject(forKey: Keys.pendingHandoffText)
        defaults.removeObject(forKey: Keys.pendingHandoffTimestamp)
        defaults.synchronize()
        guard Date().timeIntervalSince1970 - ts <= maxAgeSeconds else {
            return nil
        }
        return text
    }

    private func saveCodable<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadCodable<T: Decodable>(from defaults: UserDefaults, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
