import AVFoundation
import Speech
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Offline mode: Apple's on-device speech recognition hears you, and Apple Intelligence
/// (iOS 26, supported iPhones) applies spoken corrections. Nothing you say leaves the phone.
/// iOS 26 listens with SpeechTranscriber; SFSpeechRecognizer covers everything else.
enum OfflineSpeech {
    private static var recognizer: SFSpeechRecognizer? { SFSpeechRecognizer(locale: Locale(identifier: "en-US")) }

    static var isSupported: Bool {
        if #available(iOS 26.0, *), SpeechTranscriber.isAvailable { return true }
        return recognizer?.supportsOnDeviceRecognition == true
    }

    /// Downloads Apple's speech model if this iPhone needs it. Needs internet that one time.
    /// Returns why offline mode can't listen yet, or nil when it can.
    static func prepare() async -> String? {
        if #available(iOS 26.0, *), SpeechTranscriber.isAvailable, let transcriber = await newTranscriber() {
            do {
                if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                    try await download.downloadAndInstall()
                }
                return nil
            } catch {
                if recognizer?.supportsOnDeviceRecognition == true { return nil }
                return "Couldn't download Apple's speech model. Connect to the internet and turn Offline mode on again."
            }
        }
        return recognizer?.supportsOnDeviceRecognition == true ? nil : "Offline speech isn't available on this iPhone."
    }

    static var isAllowed: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }

    /// Only the app can show the permission prompt; the keyboard uses the answer.
    static func requestPermission() async -> Bool {
        await withCheckedContinuation { done in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
    }

    /// Why Apple Intelligence can't fix corrections here, or nil if it can.
    static var intelligenceProblem: String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.deviceNotEligible): return "This iPhone doesn't support Apple Intelligence."
            case .unavailable(.appleIntelligenceNotEnabled): return "Turn on Apple Intelligence in iPhone Settings."
            case .unavailable(.modelNotReady): return "Apple Intelligence is still downloading."
            default: return "Apple Intelligence isn't available right now."
            }
        }
        return "Apple Intelligence needs iOS 26."
        #else
        return "This build doesn't include Apple Intelligence."
        #endif
    }

    // MARK: Speech to text

    /// `pcm` is 16 kHz mono 16-bit, as the recorders produce it.
    static func transcribe(pcm: Data, hints: [String]) async throws -> String {
        guard isAllowed else { throw GroqError.offlineNotAllowed }
        if #available(iOS 26.0, *), SpeechTranscriber.isAvailable {
            // If the new engine fails or its model isn't here yet, the older one gets a try.
            if let text = try? await analyze(pcm: pcm, hints: hints), !text.isEmpty { return text }
        }
        return try await recognize(pcm: pcm, hints: hints)
    }

    @available(iOS 26.0, *)
    private static func newTranscriber() async -> SpeechTranscriber? {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) else { return nil }
        return SpeechTranscriber(locale: locale, preset: .transcription)
    }

    /// Nil when the speech model isn't installed.
    @available(iOS 26.0, *)
    private static func analyze(pcm: Data, hints: [String]) async throws -> String? {
        guard let transcriber = await newTranscriber(),
              try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) == nil,
              let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]),
              let buffer = converted(pcm, to: format) else { return nil }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let context = AnalysisContext()
        context.contextualStrings[.general] = hints
        try await analyzer.setContext(context)

        let collected = Task {
            var text = ""
            for try await result in transcriber.results where result.isFinal {
                text += String(result.text.characters)
            }
            return text
        }
        let input = AsyncStream<AnalyzerInput> { stream in
            stream.yield(AnalyzerInput(buffer: buffer))
            stream.finish()
        }
        do {
            if let end = try await analyzer.analyzeSequence(input) {
                try await analyzer.finalizeAndFinish(through: end)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        } catch {
            collected.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return try await collected.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The whole recording as one buffer in the format the analyzer asks for.
    private static func converted(_ pcm: Data, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let count = pcm.count / 2
        guard count > 0,
              let source = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: false),
              let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(count)),
              let channel = input.int16ChannelData?[0] else { return nil }
        input.frameLength = AVAudioFrameCount(count)
        pcm.withUnsafeBytes { raw in
            UnsafeMutableRawPointer(channel).copyMemory(from: raw.baseAddress!, byteCount: count * 2)
        }
        if format == source { return input }
        let capacity = AVAudioFrameCount(Double(count) * format.sampleRate / 16_000) + 1024
        guard let converter = AVAudioConverter(from: source, to: format),
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var given = false
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            if given {
                status.pointee = .endOfStream
                return nil
            }
            given = true
            status.pointee = .haveData
            return input
        }
        return failure == nil && output.frameLength > 0 ? output : nil
    }

    private static func recognize(pcm: Data, hints: [String]) async throws -> String {
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            throw GroqError.offline("Offline speech isn't available on this iPhone")
        }
        guard recognizer.isAvailable else { throw GroqError.offline("Offline speech isn't ready, try again") }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        request.contextualStrings = hints

        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false) else {
            throw GroqError.offline("Couldn't read the recording")
        }
        let samples = pcm.withUnsafeBytes { raw in raw.bindMemory(to: Int16.self).map { Float(Int16(littleEndian: $0)) / 32768 } }
        for start in stride(from: 0, to: samples.count, by: 16_000) {
            let count = min(16_000, samples.count - start)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
                  let channel = buffer.floatChannelData?[0] else { continue }
            buffer.frameLength = AVAudioFrameCount(count)
            for i in 0..<count { channel[i] = samples[start + i] }
            request.append(buffer)
        }
        request.endAudio()

        let timeout = 20 + Double(samples.count) / 16_000 / 2
        let collector = Collector()
        return try await withCheckedThrowingContinuation { done in
            // Results arrive on the main queue, so the collector is only touched there.
            DispatchQueue.main.async {
                collector.done = done
                collector.task = recognizer.recognitionTask(with: request) { result, error in
                    collector.take(result, error)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { collector.finish() }
            }
        }
    }

    /// The recognizer can start over after a pause, so finished stretches are kept as they come.
    private final class Collector: @unchecked Sendable {
        var done: CheckedContinuation<String, Error>?
        var task: SFSpeechRecognitionTask?
        private var finished: [String] = []
        private var current = ""

        func take(_ result: SFSpeechRecognitionResult?, _ error: Error?) {
            if let result {
                let text = result.bestTranscription.formattedString
                if result.speechRecognitionMetadata != nil {
                    if !text.isEmpty { finished.append(text) }
                    current = ""
                } else if !(result.isFinal && text == finished.last) {
                    current = text
                }
                if result.isFinal { finish() }
            }
            if error != nil { finish() }
        }

        func finish() {
            guard let done else { return }
            self.done = nil
            task?.cancel()
            task = nil
            let text = (finished + [current]).filter { !$0.isEmpty }.joined(separator: " ")
            if text.isEmpty { done.resume(throwing: GroqError.emptyAudio) } else { done.resume(returning: text) }
        }
    }

    // MARK: Spoken corrections

    /// Returns the text with spoken corrections applied, or the text as it was if anything goes wrong.
    static func applySpokenEdits(_ text: String) async -> String {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), SpokenEdits.isNeeded(text), intelligenceProblem == nil else { return text }
        let examples = SpokenEdits.examples.map { "Dictated: \($0.0)\nWritten: \($0.1)" }.joined(separator: "\n\n")
        let session = LanguageModelSession(instructions: SpokenEdits.instructions + "\n\nExamples:\n\n" + examples)
        guard let reply = try? await session.respond(to: "Dictated: \(text)\nWritten:", options: GenerationOptions(temperature: 0)) else { return text }
        var edited = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if edited.hasPrefix("Written:") { edited.removeFirst("Written:".count) }
        return SpokenEdits.accepted(edited, for: text) ?? text
        #else
        return text
        #endif
    }
}
