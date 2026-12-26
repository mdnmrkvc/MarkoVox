import Foundation

public struct TranscriptionResponse: Sendable {
    public let text: String
    public let rawText: String
    public let durationSeconds: Double
    public let inferenceMs: Double
}

public enum GroqError: LocalizedError, Sendable {
    case missingKey
    case emptyAudio
    case silentMic
    case unauthorized
    case rateLimited
    case unreachable(String)
    case http(Int, String)
    case badResponse
    case offlineNotAllowed
    case offline(String)

    public var errorDescription: String? {
        switch self {
        case .missingKey: return "Add your Groq key"
        case .emptyAudio: return "Didn't catch any speech"
        case .silentMic: return "The mic sent no sound, try again"
        case .unauthorized: return "Groq rejected your key"
        case .rateLimited: return "Groq limit reached, wait a moment"
        case .unreachable(let d): return "Can't reach Groq (\(d))"
        case .http(let code, let d): return "Groq error \(code): \(d)"
        case .badResponse: return "Unexpected response from Groq"
        case .offlineNotAllowed: return "Turn on Offline mode in MarkoVox"
        case .offline(let why): return why
        }
    }
}

enum GroqClient {
    static let model = "whisper-large-v3-turbo"
    private static let base = "https://api.groq.com/openai/v1/"

    fileprivate static func request(_ path: String, key: String) throws -> URLRequest {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GroqError.missingKey }
        var req = URLRequest(url: URL(string: base + path)!)
        req.timeoutInterval = 45
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        return req
    }

    fileprivate static func send(_ req: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw GroqError.unreachable(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw GroqError.badResponse }
        switch http.statusCode {
        case 200...299: return data
        case 401, 403: throw GroqError.unauthorized
        case 429: throw GroqError.rateLimited
        default: throw GroqError.http(http.statusCode, String(String(decoding: data, as: UTF8.self).prefix(120)))
        }
    }

    /// Returns the round-trip time in milliseconds if the key works.
    static func checkKey(_ key: String) async throws -> Double {
        let start = Date()
        _ = try await send(try request("models", key: key))
        return Date().timeIntervalSince(start) * 1000
    }

    static func transcribe(wav: Data, key: String, hints: [String]) async throws -> String {
        var req = try request("audio/transcriptions", key: key)
        req.httpMethod = "POST"
        let boundary = "LocalWhisper-\(UUID().uuidString)"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        field("model", model)
        field("response_format", "verbose_json")
        field("temperature", "0")
        if !hints.isEmpty { field("prompt", String(hints.joined(separator: ", ").prefix(600))) }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"dictation.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8))
        body.append(wav)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        req.httpBody = body

        struct Reply: Decodable {
            struct Segment: Decodable { let text: String; let no_speech_prob: Double?; let avg_logprob: Double? }
            let text: String
            let segments: [Segment]?
        }
        let data = try await send(req)
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw GroqError.badResponse }
        // Leave out stretches Whisper itself marks as probably not speech.
        guard let segments = reply.segments, !segments.isEmpty else { return reply.text }
        let spoken = segments.filter { ($0.no_speech_prob ?? 0) < 0.6 || ($0.avg_logprob ?? 0) > -0.7 }
        return spoken.count == segments.count ? reply.text : spoken.map(\.text).joined()
    }
}

extension GroqClient {
    /// Returns the text with spoken corrections applied, or the text as it was if anything goes wrong.
    static func applySpokenEdits(_ text: String, key: String) async -> String {
        guard SpokenEdits.isNeeded(text), var req = try? request("chat/completions", key: key) else { return text }
        let body: [String: Any] = [
            "model": SpokenEdits.model,
            "messages": SpokenEdits.messages(for: text),
            "temperature": 0,
            "reasoning_effort": "low",
            "include_reasoning": false,
            "max_completion_tokens": 1024 + text.count,
        ]
        req.httpMethod = "POST"
        req.timeoutInterval = 5
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        struct Reply: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String? }
                let message: Message
                let finish_reason: String?
            }
            let choices: [Choice]
        }
        guard let data = try? await send(req), let reply = try? JSONDecoder().decode(Reply.self, from: data),
              let choice = reply.choices.first, choice.finish_reason != "length", let edited = choice.message.content else { return text }
        return SpokenEdits.accepted(edited, for: text) ?? text
    }
}

/// Collects audio while you speak, then sends it to Groq in one request.
public actor GroqSession {
    private let apiKey: String
    private let mode: TranscriptionMode
    private let dictionary: [DictionaryEntry]
    private let context: String?
    private let smartSpacing: Bool
    private let fixCorrections: Bool
    private let offline: Bool
    private var pcm = Data()

    public init(apiKey: String, mode: TranscriptionMode, dictionary: [DictionaryEntry], context: String?, smartSpacing: Bool, fixCorrections: Bool, offline: Bool) {
        self.offline = offline
        self.fixCorrections = fixCorrections
        self.apiKey = apiKey
        self.mode = mode
        self.dictionary = dictionary
        self.context = context
        self.smartSpacing = smartSpacing
    }

    public func appendPCMChunk(_ chunk: Data) { pcm.append(chunk) }

    public func cancel() { pcm = Data() }

    /// `fallbackPCM` is the recorder's own buffer, used so no late chunk is lost.
    public func finish(fallbackPCM: Data) async throws -> TranscriptionResponse {
        let audio = fallbackPCM.count >= pcm.count ? fallbackPCM : pcm
        pcm = Data()
        guard audio.count >= 640 else { throw GroqError.emptyAudio }
        let start = Date()
        switch SpeechAudio.check(audio) {
        case .silent: throw GroqError.silentMic
        case .tooQuiet: throw GroqError.emptyAudio
        case .speech: break
        }
        let levelled = SpeechAudio.levelled(audio)
        let hints = dictionary.map { $0.replacement }
        let seconds = AudioWAVEncoder.durationSeconds(forPCM16Bytes: audio.count, sampleRate: 16_000)
        func response(_ raw: String, _ meant: String) -> TranscriptionResponse {
            TranscriptionResponse(
                text: TextCleanup.clean(meant, mode: mode, dictionary: dictionary, context: context, smartSpacing: smartSpacing),
                rawText: raw,
                durationSeconds: seconds,
                inferenceMs: Date().timeIntervalSince(start) * 1000
            )
        }
        func onPhone() async throws -> TranscriptionResponse {
            let raw = try await OfflineSpeech.transcribe(pcm: levelled, hints: hints)
            let meant = fixCorrections ? await OfflineSpeech.applySpokenEdits(raw) : raw
            return response(raw, meant)
        }
        if offline { return try await onPhone() }
        let wav = AudioWAVEncoder.encodePCM16ToWAV(pcmData: levelled, sampleRate: 16_000, channels: 1)
        var raw: String
        do {
            raw = try await GroqClient.transcribe(wav: wav, key: apiKey, hints: hints)
        } catch GroqError.unreachable(let why) {
            // No connection: listen on the phone, if speech recognition was allowed in the app.
            guard OfflineSpeech.isAllowed, OfflineSpeech.isSupported else { throw GroqError.unreachable(why) }
            return try await onPhone()
        }
        if SpeechAudio.looksInvented(raw, hints: hints) {
            // Ask again without the dictionary. Real words survive this; made-up ones change or vanish.
            let first = raw
            raw = try await GroqClient.transcribe(wav: wav, key: apiKey, hints: [])
            if SpeechAudio.looksInvented(raw, hints: []), first != raw || raw.lowercased().contains("www") { throw GroqError.emptyAudio }
        }
        let meant = fixCorrections ? await GroqClient.applySpokenEdits(raw, key: apiKey) : raw
        return response(raw, meant)
    }
}
