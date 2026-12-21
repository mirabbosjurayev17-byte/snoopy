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

    var hint: String {
        switch self {
        case .fn: return "Fn ni ushlab gapiring yoki ikki marta bosing"
        case .rightOption: return "Oʻng ⌥ ni ushlab gapiring yoki bir marta bosing"
        }
    }
}

enum LanguageMode: String, CaseIterable {
    case mixed = "uz-Latin-Russian"
    case uzbekLatin = "uz-Latn"
    case uzbekCyrillic = "uz-Cyrl"
    case english = "en"

    var title: String {
        switch self {
        case .mixed: return "Aralash (oʻzbek + rus + ingliz)"
        case .uzbekLatin: return "Oʻzbekcha (lotin)"
        case .uzbekCyrillic: return "Oʻzbekcha (kirill)"
        case .english: return "English"
        }
    }

    var shortTitle: String {
        switch self {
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
            "language": LanguageMode.mixed.rawValue,
            "phrases": "",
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
        get { LanguageMode(rawValue: defaults.string(forKey: "language") ?? "") ?? .mixed }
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

    var didOnboard: Bool {
        get { defaults.bool(forKey: "didOnboard") }
        set { defaults.set(newValue, forKey: "didOnboard") }
    }

    private func notify() {
        NotificationCenter.default.post(name: SettingsStore.didChange, object: nil)
    }
}
