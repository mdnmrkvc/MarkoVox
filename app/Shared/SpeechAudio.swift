import Foundation

/// Checks and prepares a recording (16 kHz, 16-bit mono) before it goes to Whisper, which invents
/// words when it is handed silence.
enum SpeechAudio {
    enum Verdict: Equatable { case silent, tooQuiet, speech }

    private static let frame = 480      // 30 ms

    private static func samples(_ pcm: Data) -> [Int16] {
        var out = [Int16](repeating: 0, count: pcm.count / 2)
        _ = out.withUnsafeMutableBytes { pcm.copyBytes(to: $0, from: pcm.startIndex..<pcm.startIndex + ($0.count)) }
        return out
    }

    /// Loudness of each 30 ms, 0...1, with any constant offset removed.
    private static func loudness(_ s: [Int16]) -> [Double] {
        stride(from: 0, to: max(0, s.count - frame + 1), by: frame).map { i in
            var sum = 0.0, squares = 0.0
            for k in i..<i + frame { let v = Double(s[k]) / 32768; sum += v; squares += v * v }
            let mean = sum / Double(frame)
            return max(0, squares / Double(frame) - mean * mean).squareRoot()
        }
    }

    static func check(_ pcm: Data) -> Verdict {
        let s = samples(pcm)
        guard let top = s.map({ abs(Int($0)) }).max(), top > 3 else { return .silent }
        let frames = loudness(s).sorted()
        guard frames.count > 3 else { return .speech }
        let loud = frames[Int(Double(frames.count - 1) * 0.95)]
        return loud < 0.0006 ? .tooQuiet : .speech
    }

    /// Brings quiet speech up to a normal level. Peaks are rounded off so they never crackle.
    static func levelled(_ pcm: Data) -> Data {
        let s = samples(pcm)
        let frames = loudness(s).sorted()
        guard frames.count > 3 else { return pcm }
        let loud = frames[Int(Double(frames.count - 1) * 0.9)]
        let gain = min(40, 0.12 / max(loud, 0.0001))
        guard gain > 1.3 else { return pcm }
        let out = s.map { v -> Int16 in
            let x = Double(v) / 32768 * gain
            let y = abs(x) < 0.6 ? x : (x < 0 ? -1 : 1) * (0.6 + 0.38 * tanh((abs(x) - 0.6) / 0.38))
            return Int16(max(-32767, min(32767, y * 32767)))
        }
        return out.withUnsafeBytes { Data($0) }
    }

    private static func words(_ t: String) -> [String] {
        t.lowercased().split { !($0.isLetter || $0.isNumber) }.map(String.init)
    }

    /// Text that is only a web address, or only words from the dictionary, is what Whisper makes up from noise.
    static func looksInvented(_ text: String, hints: [String]) -> Bool {
        let found = words(text)
        guard !found.isEmpty else { return false }
        let filler: Set<String> = ["www", "http", "https", "com", "org", "net", "co", "io", "ai"]
        if found.contains("www") || found.contains("http") || found.contains("https"), !text.trimmingCharacters(in: .whitespaces).contains(" ") { return true }
        let known = Set(hints.flatMap(words)).union(filler)
        return found.allSatisfy(known.contains)
    }
}
