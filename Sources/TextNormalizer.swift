import Foundation

/// Converts the model's Common Voice style Uzbek Latin orthography (Turkish diacritics)
/// to standard Uzbek Latin: ş→sh, ç→ch, ğ→gʻ, ö→oʻ, ü→u.
/// Cyrillic (Russian) and English text is left untouched.
enum TextNormalizer {
    static func normalize(_ text: String) -> String {
        var out = String()
        out.reserveCapacity(text.count + 8)
        for ch in text {
            switch ch {
            case "ş": out += "sh"
            case "Ş": out += "Sh"
            case "ç": out += "ch"
            case "Ç": out += "Ch"
            case "ğ": out += "g\u{02BB}"
            case "Ğ": out += "G\u{02BB}"
            case "ö": out += "o\u{02BB}"
            case "Ö": out += "O\u{02BB}"
            case "ü": out += "u"
            case "Ü": out += "U"
            default: out.append(ch)
            }
        }
        return out
    }

    /// Orthography mapping followed by user dictionary replacements.
    static func normalize(_ text: String, rules: [ReplacementRule]) -> String {
        DictionaryRules.apply(rules, to: normalize(text))
    }
}
