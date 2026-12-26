import Foundation

/// On-device port of the original server's transcript cleanup (server/postprocess.py).
enum TextCleanup {
    private static func re(_ pattern: String, _ caseInsensitive: Bool = true) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    }
    private static func sub(_ r: NSRegularExpression, _ s: String, _ template: String) -> String {
        r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: template)
    }
    private static func map(_ r: NSRegularExpression, _ s: String, _ f: ([String]) -> String) -> String {
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in r.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            out += f((0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) })
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }

    private static let filler = #"(?:um+|uh+|uhm+|erm+|hmm+|mm-?hmm)"#
    private static let allowedDoubles: Set<String> = ["had", "that", "is", "was", "do", "can", "will", "very", "really", "so"]
    private static let keepCaps: Set<String> = ["I", "I'm", "I've", "I'll", "I'd"]

    private static func applyDictionary(_ text: String, _ entries: [DictionaryEntry]) -> (String, Set<String>) {
        var result = text
        var protected = Set<String>()
        for e in entries.sorted(by: { $0.spoken.count > $1.spoken.count }) {
            let spoken = e.spoken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = spoken.first, let last = spoken.last else { continue }
            func isWord(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }
            let pattern = (isWord(first) ? #"\b"# : "") + NSRegularExpression.escapedPattern(for: spoken) + (isWord(last) ? #"\b"# : "")
            let r = re(pattern, !e.caseSensitive)
            guard r.firstMatch(in: result, range: NSRange(result.startIndex..., in: result)) != nil else { continue }
            result = sub(r, result, NSRegularExpression.escapedTemplate(for: e.replacement))
            if let token = e.replacement.split(separator: " ").first, token.contains(where: { $0.isUppercase }) {
                protected.insert(String(token))
            }
        }
        return (result, protected)
    }

    static func clean(_ raw: String, mode: TranscriptionMode, dictionary: [DictionaryEntry], context: String?, smartSpacing: Bool) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "" }
        text = EmojiWords.replaceSpoken(in: text)

        text = sub(re(#"\s*[,.]?\s*\bnew paragraph\b[.,]?\s*"#), text, "\n\n")
        text = sub(re(#"\s*[,.]?\s*\bnew line\b[.,]?\s*"#), text, "\n")
        text = sub(re(#"[ \t]*[.,;:]?[ \t]*\bexclamation\s+(?:point|mark)\b[.,;:]?"#), text, "!")
        text = sub(re(#"[ \t]*[.,;:]?[ \t]*\bquestion\s+mark\b[.,;:]?"#), text, "?")
        text = sub(re(#"!\s*!"#), text, "!")
        text = sub(re(#"\?\s*\?"#), text, "?")
        text = sub(re(#"([!?])([A-Za-z0-9])"#), text, "$1 $2")

        // Fillers
        let leading = re(#"(^|[.!?]\s+|\n)"# + filler + #"(?:[,\s]+|$)"#)
        for _ in 0..<4 { text = sub(leading, text, "$1") }
        text = sub(re(#"(?:,\s*)?\b"# + filler + #"\b(?:,\s*|\s+)"#), text, " ")
        text = sub(re(#",\s*,+"#), text, ",")
        text = sub(re(#"[ \t]+([,.;:!?])"#), text, "$1")
        text = sub(re(#"[ \t]{2,}"#), text, " ").trimmingCharacters(in: .whitespaces)
        text = sub(re(#"^[,;:\s]+"#), text, "")

        // Stutters
        text = map(re(#"\b([A-Za-z']+)\s+\1\b"#), text) { g in
            allowedDoubles.contains(g[1].lowercased()) ? g[0] : g[1]
        }

        // Spoken bullets
        text = sub(re(#"(?:[ \t]*[.,;:]?[ \t]*)\b(?:(?:next|new)\s+bullet(?:\s+point)?|bullet\s+point)\b[ \t]*[:,.-]?[ \t]*"#), text, "\n- ")
        text = map(re(#"(^|\n|[.!?][ \t]+)bullet\b(?!\s+(?:train|proof|hole|holes|points|journal|belt|wound|wounds|time))\s*[:,.-]?[ \t]*(?=\S)"#), text) { g in
            g[1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? g[1] + "- " : "\n- "
        }
        if text.contains("\n- ") || text.hasPrefix("- ") {
            text = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
        }

        text = map(re(#"(^|[.!?]\s+|\n|-\s+)([a-z])"#, false), text) { g in g[1] + g[2].uppercased() }

        var protected = Set<String>()
        func stripPeriod() {
            if text.hasSuffix(".") && !text.hasSuffix("..") { text.removeLast() }
        }
        if mode == .veryCasual {
            (text, _) = applyDictionary(text, dictionary.filter { !$0.caseSensitive })
            text = text.lowercased()
            (text, protected) = applyDictionary(text, dictionary.filter { $0.caseSensitive })
            stripPeriod()
        } else {
            (text, protected) = applyDictionary(text, dictionary)
            if mode == .casual { stripPeriod() }
        }

        text = sub(re(#"[ \t]+([,.;:!?])"#), text, "$1")
        text = sub(re(#"[ \t]{2,}"#), text, " ")
        text = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return applyContext(text, context, protected, smartSpacing, mode == .veryCasual)
    }

    private static func applyContext(_ text: String, _ context: String?, _ protected: Set<String>, _ smartSpacing: Bool, _ keepLower: Bool) -> String {
        guard !text.isEmpty, let ctx = context, !ctx.isEmpty else { return text }
        var out = text
        var trimmed = ctx
        while let c = trimmed.last, c == " " || c == "\t" { trimmed.removeLast() }
        let midSentence = trimmed.last.map { !".!?\n\r([{—–".contains($0) } ?? false

        if midSentence && !keepLower && !out.hasPrefix("- ") {
            let word = String(out.prefix(while: { ($0.isASCII && $0.isLetter) || $0 == "'" }))
            let acronym = word.count >= 2 && word == word.uppercased()
            let brand = word.dropFirst().contains(where: { $0.isUppercase })
            if let f = word.first, f.isUppercase, !keepCaps.contains(word), !protected.contains(word), !acronym, !brand {
                out = f.lowercased() + out.dropFirst()
            }
        }
        if smartSpacing, let last = ctx.last, !last.isWhitespace, !"([{\"'\u{201c}\u{2018}/".contains(last),
           let first = out.first, !first.isWhitespace, !".,!?;:)]}\"'".contains(first) {
            out = " " + out
        }
        return out
    }
}
