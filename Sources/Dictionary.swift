import Foundation

/// One explicit post-processing rule: "wrong = right" (e.g. "odov = Odoo").
/// Matching is case-insensitive and only on whole words / phrases.
struct ReplacementRule: Equatable {
    let from: String
    let to: String
    private let regex: NSRegularExpression

    init?(from: String, to: String) {
        let f = from.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = to.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !f.isEmpty, !t.isEmpty else { return nil }
        let escaped = NSRegularExpression.escapedPattern(for: f)
        // Unicode-aware word boundaries: letters/digits on either side block a match.
        let pattern = "(?i)(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        self.from = f
        self.to = t
        self.regex = re
    }

    func apply(to text: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(
            in: text, options: [], range: range,
            withTemplate: NSRegularExpression.escapedTemplate(for: to)
        )
    }
}

enum DictionaryRules {
    /// Parses lines like "odov = Odoo", "snupi -> Snoopy" or "snupi → Snoopy".
    /// Empty lines and lines starting with # are ignored.
    static func parse(_ text: String) -> [ReplacementRule] {
        var rules: [ReplacementRule] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let parts: (String, String)?
            if let r = line.range(of: "→") {
                parts = (String(line[..<r.lowerBound]), String(line[r.upperBound...]))
            } else if let r = line.range(of: "->") {
                parts = (String(line[..<r.lowerBound]), String(line[r.upperBound...]))
            } else if let r = line.range(of: "=") {
                parts = (String(line[..<r.lowerBound]), String(line[r.upperBound...]))
            } else {
                parts = nil
            }
            guard let (from, to) = parts, let rule = ReplacementRule(from: from, to: to) else { continue }
            rules.append(rule)
        }
        return rules
    }

    static func apply(_ rules: [ReplacementRule], to text: String) -> String {
        guard !rules.isEmpty else { return text }
        return rules.reduce(text) { $1.apply(to: $0) }
    }
}
