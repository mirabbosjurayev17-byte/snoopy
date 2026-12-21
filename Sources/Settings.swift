import Foundation

enum HotkeyChoice: String {
    case fn = "fn"
    case rightOption = "rightOption"

    var title: String {
        switch self {
        case .fn: return "Fn (🌐)"
        case .rightOption: return "Oʻng ⌥"
        }
    }
}

enum LanguageMode: String, CaseIterable {
    case auto = "auto"
    case mixed = "uz-Latin-Russian"
    case uzbekLatin = "uz-Latn"
    case uzbekCyrillic = "uz-Cyrl"
    case english = "en"

    var title: String {
        switch self {
        case .auto: return "Avtomatik (oʻzbek + rus + ingliz)"
        case .mixed: return "Aralash (oʻzbek + rus + ingliz)"
        case .uzbekLatin: return "Oʻzbekcha (lotin)"
        case .uzbekCyrillic: return "Oʻzbekcha (kirill)"
        case .english: return "English"
        }
    }

    var shortTitle: String {
        switch self {
        case .auto: return "Avto"
        case .mixed: return "Aralash"
        case .uzbekLatin: return "Oʻzbekcha"
        case .uzbekCyrillic: return "Kirill"
        case .english: return "English"
        }
    }
}

final class SettingsStore {
    static let shared = SettingsStore()
    static let didChange = Notification.Name("Snoopy.settingsDidChange")

    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: [
            "hotkey": HotkeyChoice.rightOption.rawValue,
            "language": LanguageMode.auto.rawValue,
            "phrases": "",
            "replacements": "",
            "soundEnabled": true,
            "fastMode": false,
        ])
    }

    var hotkey: HotkeyChoice {
        get { HotkeyChoice(rawValue: defaults.string(forKey: "hotkey") ?? "") ?? .rightOption }
        set {
            defaults.set(newValue.rawValue, forKey: "hotkey")
            notify()
        }
    }

    var language: LanguageMode {
        get { LanguageMode(rawValue: defaults.string(forKey: "language") ?? "") ?? .auto }
        set {
            defaults.set(newValue.rawValue, forKey: "language")
            notify()
        }
    }

    /// Custom words / names passed to tinyasr's context biasing (comma or newline separated).
    var phrases: String {
        get { defaults.string(forKey: "phrases") ?? "" }
        set {
            defaults.set(newValue, forKey: "phrases")
            notify()
        }
    }

    var phraseList: [String] {
        phrases
            .split(whereSeparator: { ",\n;".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Explicit post-processing rules, one per line: "wrong = right" (e.g. "odov = Odoo").
    var replacements: String {
        get { defaults.string(forKey: "replacements") ?? "" }
        set {
            defaults.set(newValue, forKey: "replacements")
            notify()
        }
    }

    var soundEnabled: Bool {
        get { defaults.bool(forKey: "soundEnabled") }
        set {
            defaults.set(newValue, forKey: "soundEnabled")
            notify()
        }
    }

    /// Beam width 1 instead of 4: ~2x faster, slightly less accurate (for slower Macs).
    var fastMode: Bool {
        get { defaults.bool(forKey: "fastMode") }
        set {
            defaults.set(newValue, forKey: "fastMode")
            notify()
        }
    }

    var didOnboard: Bool {
        get { defaults.bool(forKey: "didOnboard") }
        set { defaults.set(newValue, forKey: "didOnboard") }
    }

    private func notify() {
        NotificationCenter.default.post(name: SettingsStore.didChange, object: nil)
    }
}
