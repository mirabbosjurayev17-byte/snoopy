import Foundation

/// Deterministic post-processing for final transcripts: voice commands, smart numbers, spacing.
enum SmartText {
    // MARK: - Pipeline

    static func processFinal(_ text: String, rules: [ReplacementRule] = [], enabled: Bool = true) -> String {
        guard !text.isEmpty else { return text }
        var out = text
        if enabled {
            out = applyVoiceCommands(out)
            out = normalizeNumbers(out)
            out = cleanupSpacing(out)
            out = collapseRepeatedWords(out)
            out = removeFillers(out)
            out = cleanupSpacing(out)
        }
        out = DictionaryRules.apply(rules, to: out)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Removes only clear hesitation sounds (not meaningful words like "ana"/"shunday").
    static func removeFillers(_ input: String) -> String {
        let pattern = "(?<![\\p{L}\\p{N}])(?:ee+|ehm+|em+|hmm+|hm+|mmm+|uh+|um+|ээ+|эм+|хм+|ммм+)(?![\\p{L}\\p{N}])[,.!?]?\\s*"
        var text = replace(pattern, in: input, with: "")
        text = text.replacingOccurrences(of: "  ", with: " ")
        return text
    }

    // MARK: - Voice commands

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // Force case-insensitive; the pattern is authored by us.
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        let re = regex(pattern)
        let range = NSRange(text.startIndex..., in: text)
        return re.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }

    static func applyVoiceCommands(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return text }

        // 1) Deletion commands at the very end of the text.
        text = applyEndDeletions(text)

        // 2) Multi-word structural commands.
        let newParagraph = "(?:yangi\\s+paragraf|new\\s+paragraph|новый\\s+абзац)"
        let newLine = "(?:yangi\\s+qator|new\\s+line|новая\\s+строка|с\\s+новой\\s+строки)"
        let question = "(?:so['ʻ’ʼ]?roq\\s+belgisi|savol\\s+belgisi|question\\s+mark|вопросительный\\s+знак)"
        let exclaim = "(?:undov\\s+belgisi|exclamation\\s+mark|восклицательный\\s+знак)"
        let colon = "(?:ikki\\s+nuqta|colon|двоеточие)"

        text = replace("\\b\(newParagraph)\\b[.!?]?", in: text, with: "\n\n")
        text = replace("\\b\(newLine)\\b[.!?]?", in: text, with: "\n")
        text = replace("\\b\(question)\\b[.!?]?", in: text, with: "?")
        text = replace("\\b\(exclaim)\\b[.!?]?", in: text, with: "!")
        text = replace("\\b\(colon)\\b[.!?]?", in: text, with: ":")

        // 3) Single-word punctuation commands.
        let comma = "(?:vergul|comma|запятая|запятую)"
        let period = "(?:nuqta|full\\s+stop|period|точка|точку)"
        text = replace("(?<![\\p{L}\\p{N}])\(comma)(?![\\p{L}\\p{N}])[.!?]?", in: text, with: ",")
        text = replace("(?<![\\p{L}\\p{N}])\(period)(?![\\p{L}\\p{N}])[.!?]?", in: text, with: ".")

        return cleanupSpacing(text)
    }

    private static func applyEndDeletions(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // "oxirgi gapni o'chir" / "scratch that" → drop the last sentence.
        let sentenceDelete = "(?:oxirgi\\s+gapni\\s+(?:o['ʻ’ʼ]?chir|ochir)|scratch\\s+that|удали\\s+последнее\\s+предложение|удали\\s+последнюю\\s+фразу)[.!?]?\\s*$"
        if let re = try? NSRegularExpression(pattern: sentenceDelete, options: [.caseInsensitive]) {
            let range = NSRange(text.startIndex..., in: text)
            if let match = re.firstMatch(in: text, options: [], range: range), let r = Range(match.range, in: text) {
                text = String(text[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                text = dropLastSentence(text)
                return text
            }
        }
        // "o'chir" / "удали" / "delete" at the end → drop the last word before it.
        let wordDelete = "(?:(?<![\\p{L}\\p{N}])(?:o['ʻ’ʼ]?chir|ochir|удали|delete|scratch)(?![\\p{L}\\p{N}])[.!?]?\\s*$)"
        if let re = try? NSRegularExpression(pattern: wordDelete, options: [.caseInsensitive]) {
            let range = NSRange(text.startIndex..., in: text)
            if let match = re.firstMatch(in: text, options: [], range: range), let r = Range(match.range, in: text) {
                let head = String(text[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                return dropLastWord(head)
            }
        }
        return text
    }

    private static func dropLastSentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        let chars = Array(trimmed)
        var i = chars.count - 1
        // Skip the last sentence's trailing punctuation, then its text, then the previous sentence end.
        while i >= 0, ".!?".contains(chars[i]) { i -= 1 }
        while i >= 0, !".!?".contains(chars[i]) { i -= 1 }
        if i < 0 { return "" }
        // i is the punctuation that ends the previous sentence.
        return String(chars[0...i]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func dropLastWord(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        if let idx = trimmed.lastIndex(where: { $0 == " " || $0 == "\n" }) {
            return String(trimmed[..<idx]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    // MARK: - Spacing / capitalization

    static func cleanupSpacing(_ input: String) -> String {
        var text = input
        // Collapse runs of spaces/tabs.
        text = replace("[ \\t]{2,}", in: text, with: " ")
        // No space before punctuation.
        text = replace("[ \\t]+([.,!?:;])", in: text, with: "$1")
        // Space after comma/colon when between letters (not for decimals 3,5 or times 12:30).
        text = replace("(?<=[\\p{L}\\p{N}])([,;:])(?=[\\p{L}])", in: text, with: "$1 ")
        // Space after sentence punctuation when it is not inside a word/domain (github.com stays intact).
        text = replace("(?<![\\p{L}\\p{N}])([.!?])(?=[\\p{L}])", in: text, with: "$1 ")
        // Spaces around newlines.
        text = replace("[ \\t]*\\n[ \\t]*", in: text, with: "\n")
        text = replace("\\n{3,}", in: text, with: "\n\n")
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Capitalize sentence starts.
        text = capitalizeSentences(text)
        return text
    }

    private static func capitalizeSentences(_ input: String) -> String {
        let chars = Array(input)
        var result = ""
        result.reserveCapacity(input.count)
        var startOfSentence = true
        for i in 0..<chars.count {
            let ch = chars[i]
            if startOfSentence && ch.isLetter {
                result.append(contentsOf: String(ch).uppercased())
                startOfSentence = false
                continue
            }
            result.append(ch)
            if ch == "\n" {
                startOfSentence = true
            } else if ".!?".contains(ch) {
                let nextIsBoundary = (i + 1 >= chars.count) || chars[i + 1].isWhitespace
                if nextIsBoundary { startOfSentence = true }
            } else if !ch.isWhitespace {
                startOfSentence = false
            }
        }
        return result
    }

    /// "men men bugun" → "men bugun" (case-insensitive, adjacent identical words).
    static func collapseRepeatedWords(_ input: String) -> String {
        let tokens = input.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var out: [String] = []
        var previous = ""
        for token in tokens {
            let core = token.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).lowercased()
            if !core.isEmpty && core == previous && token == token.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?:;")) {
                continue
            }
            out.append(token)
            if !core.isEmpty { previous = core }
        }
        return out.joined(separator: " ")
    }

    // MARK: - Number words

    private static let uzUnits: [String: Int] = [
        "nol": 0, "bir": 1, "ikki": 2, "uch": 3, "to'rt": 4, "besh": 5, "olti": 6, "yetti": 7, "sakkiz": 8, "to'qqiz": 9,
        "o'n": 10, "yigirma": 20, "o'ttiz": 30, "qirq": 40, "ellik": 50, "oltmish": 60, "yetmish": 70, "sakson": 80, "to'qson": 90,
    ]
    private static let ruUnits: [String: Int] = [
        "ноль": 0, "нуль": 0, "один": 1, "одна": 1, "одно": 1, "два": 2, "две": 2, "три": 3, "четыре": 4, "пять": 5,
        "шесть": 6, "семь": 7, "восемь": 8, "девять": 9, "десять": 10, "одиннадцать": 11, "двенадцать": 12,
        "тринадцать": 13, "четырнадцать": 14, "пятнадцать": 15, "шестнадцать": 16, "семнадцать": 17,
        "восемнадцать": 18, "девятнадцать": 19, "двадцать": 20, "тридцать": 30, "сорок": 40, "пятьдесят": 50,
        "шестьдесят": 60, "семьдесят": 70, "восемьдесят": 80, "девяносто": 90,
        "сто": 100, "двести": 200, "триста": 300, "четыреста": 400, "пятьсот": 500, "шестьсот": 600,
        "семьсот": 700, "восемьсот": 800, "девятьсот": 900,
    ]
    private static let uzHundred = "yuz"
    private static let uzScales: [String: Int] = ["ming": 1_000, "million": 1_000_000, "milliard": 1_000_000_000]
    private static let ruScales: [String: Int] = [
        "тысяча": 1_000, "тысячи": 1_000, "тысяч": 1_000,
        "миллион": 1_000_000, "миллиона": 1_000_000, "миллионов": 1_000_000,
        "миллиард": 1_000_000_000, "миллиарда": 1_000_000_000, "миллиардов": 1_000_000_000,
    ]

    private static func normalizeApostrophes(_ s: String) -> String {
        s.replacingOccurrences(of: "ʻ", with: "'")
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "ʼ", with: "'")
            .lowercased()
    }

    private static func numberValue(_ word: String) -> (value: Int, kind: Int)? {
        // kind: 0 = additive (<100 / ru hundreds), 1 = uz "yuz" (multiplicative 100), 2 = scale (1000+)
        let w = normalizeApostrophes(word)
        if let v = uzUnits[w] { return (v, 0) }
        if w == uzHundred { return (100, 1) }
        if let v = uzScales[w] { return (v, 2) }
        if let v = ruUnits[w] { return (v, 0) }
        if let v = ruScales[w] { return (v, 2) }
        return nil
    }

    private static func formatNumber(_ value: Int) -> String {
        let s = String(value)
        guard value >= 1000 else { return s }
        var groups: [String] = []
        var idx = s.endIndex
        while idx > s.startIndex {
            let start = s.index(idx, offsetBy: -3, limitedBy: s.startIndex) ?? s.startIndex
            groups.insert(String(s[start..<idx]), at: 0)
            idx = start
        }
        return groups.joined(separator: " ")
    }

    static func normalizeNumbers(_ input: String) -> String {
        let tokens = input.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard !tokens.isEmpty else { return input }
        var output: [String] = []
        var i = 0
        while i < tokens.count {
            // Split token into leading punctuation, core, trailing punctuation.
            let raw = tokens[i]
            let lead = String(raw.prefix(while: { !$0.isLetter && !$0.isNumber }))
            let trail = String(raw.reversed().prefix(while: { !$0.isLetter && !$0.isNumber }).reversed())
            let core = String(raw.dropFirst(lead.count).dropLast(trail.count))
            guard !core.isEmpty, let first = numberValue(core) else {
                output.append(raw)
                i += 1
                continue
            }
            _ = first
            var j = i
            var parts: [(value: Int, kind: Int, trail: String)] = []
            while j < tokens.count {
                let t = tokens[j]
                let tLead = t.prefix(while: { !$0.isLetter && !$0.isNumber })
                let tTrail = String(t.reversed().prefix(while: { !$0.isLetter && !$0.isNumber }).reversed())
                let tCore = String(t.dropFirst(tLead.count).dropLast(tTrail.count))
                guard !tCore.isEmpty, let nv = numberValue(tCore) else { break }
                if j > i && !tLead.isEmpty { break } // don't merge across punctuation
                parts.append((nv.value, nv.kind, tTrail))
                j += 1
            }
            let hasScale = parts.contains { $0.kind == 2 }
            let hasHundred = parts.contains { $0.kind == 1 || $0.value >= 100 }
            if parts.count >= 2 || hasScale || hasHundred {
                let value = evaluate(parts.map { ($0.value, $0.kind) })
                if value > 0 {
                    let lastTrail = parts.last?.trail ?? ""
                    output.append(lead + formatNumber(value) + lastTrail)
                    i = j
                    continue
                }
            }
            output.append(raw)
            i += 1
        }
        return output.joined(separator: " ")
    }

    private static func evaluate(_ parts: [(value: Int, kind: Int)]) -> Int {
        var total = 0
        var current = 0
        for (value, kind) in parts {
            if kind == 1 { // multiplicative 100 ("ikki yuz")
                current = max(current, 1) * 100
            } else if kind == 2 { // scale (ming, million...)
                total += max(current, 1) * value
                current = 0
            } else {
                current += value
            }
        }
        return total + current
    }
}
