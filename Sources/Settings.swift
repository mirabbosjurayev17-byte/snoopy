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

enum HUDPosition: String, CaseIterable {
    case bottom, top, cursor

    var title: String {
        switch self {
        case .bottom: return "Pastda (markazda)"
        case .top: return "Tepada"
        case .cursor: return "Kursor yonida"
        }
    }
}

enum SoundStyle: String, CaseIterable {
    case soft, bell, tick, pop

    var title: String {
        switch self {
        case .soft: return "Yumshoq (marimba)"
        case .bell: return "Qoʻngʻiroq"
        case .tick: return "Minimal (tik)"
        case .pop: return "Pop"
        }
    }
}

enum UpdateChannel: String, CaseIterable {
    case stable, beta

    var title: String {
        switch self {
        case .stable: return "Barqaror"
        case .beta: return "Beta (sinov)"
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
            "soundStyle": SoundStyle.soft.rawValue,
            "hapticEnabled": true,
            "smartFormatting": true,
            "fastMode": false,
            "microphoneUID": "",
            "hudPosition": HUDPosition.bottom.rawValue,
            "hudOpacity": 0.93,
            "hudFontSize": 15.0,
            "powerSaver": true,
            "loggingEnabled": false,
            "updateChannel": UpdateChannel.stable.rawValue,
            "aiCleanupEnabled": false,
            "historyRetentionDays": 0,
        ])
    }

    var hotkey: HotkeyChoice {
        get { HotkeyChoice(rawValue: defaults.string(forKey: "hotkey") ?? "") ?? .rightOption }
        set { defaults.set(newValue.rawValue, forKey: "hotkey"); notify() }
    }

    var language: LanguageMode {
        get { LanguageMode(rawValue: defaults.string(forKey: "language") ?? "") ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: "language"); notify() }
    }

    /// Custom words / names passed to tinyasr's context biasing (comma or newline separated).
    var phrases: String {
        get { defaults.string(forKey: "phrases") ?? "" }
        set { defaults.set(newValue, forKey: "phrases"); notify() }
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
        set { defaults.set(newValue, forKey: "replacements"); notify() }
    }

    var soundEnabled: Bool {
        get { defaults.bool(forKey: "soundEnabled") }
        set { defaults.set(newValue, forKey: "soundEnabled"); notify() }
    }

    var soundStyle: SoundStyle {
        get { SoundStyle(rawValue: defaults.string(forKey: "soundStyle") ?? "") ?? .soft }
        set { defaults.set(newValue.rawValue, forKey: "soundStyle"); notify() }
    }

    var hapticEnabled: Bool {
        get { defaults.bool(forKey: "hapticEnabled") }
        set { defaults.set(newValue, forKey: "hapticEnabled"); notify() }
    }

    /// Voice commands (vergul, yangi qator, o'chir...) + number normalization + spacing.
    var smartFormatting: Bool {
        get { defaults.bool(forKey: "smartFormatting") }
        set { defaults.set(newValue, forKey: "smartFormatting"); notify() }
    }

    /// Beam width 1 instead of 4: ~2x faster, slightly less accurate (for slower Macs).
    var fastMode: Bool {
        get { defaults.bool(forKey: "fastMode") }
        set { defaults.set(newValue, forKey: "fastMode"); notify() }
    }

    /// On battery: tinyasr low_cpu + beam 1 automatically.
    var powerSaver: Bool {
        get { defaults.bool(forKey: "powerSaver") }
        set { defaults.set(newValue, forKey: "powerSaver"); notify() }
    }

    var microphoneUID: String {
        get { defaults.string(forKey: "microphoneUID") ?? "" }
        set { defaults.set(newValue, forKey: "microphoneUID"); notify() }
    }

    var hudPosition: HUDPosition {
        get { HUDPosition(rawValue: defaults.string(forKey: "hudPosition") ?? "") ?? .bottom }
        set { defaults.set(newValue.rawValue, forKey: "hudPosition"); notify() }
    }

    var hudOpacity: Double {
        get { defaults.double(forKey: "hudOpacity") }
        set { defaults.set(newValue, forKey: "hudOpacity"); notify() }
    }

    var hudFontSize: Double {
        get { defaults.double(forKey: "hudFontSize") }
        set { defaults.set(newValue, forKey: "hudFontSize"); notify() }
    }

    /// Opt-in local log file at ~/Library/Logs/Snoopy.log (no transcript content).
    var loggingEnabled: Bool {
        get { defaults.bool(forKey: "loggingEnabled") }
        set { defaults.set(newValue, forKey: "loggingEnabled"); notify() }
    }

    var updateChannel: UpdateChannel {
        get { UpdateChannel(rawValue: defaults.string(forKey: "updateChannel") ?? "") ?? .stable }
        set { defaults.set(newValue.rawValue, forKey: "updateChannel"); notify() }
    }

    /// Optional local LLM cleanup (llama.cpp + small Qwen model).
    var aiCleanupEnabled: Bool {
        get { defaults.bool(forKey: "aiCleanupEnabled") }
        set { defaults.set(newValue, forKey: "aiCleanupEnabled"); notify() }
    }

    /// 0 = keep forever; otherwise entries older than N days are removed (favorites are kept).
    var historyRetentionDays: Int {
        get { defaults.integer(forKey: "historyRetentionDays") }
        set { defaults.set(newValue, forKey: "historyRetentionDays"); notify() }
    }

    var didOnboard: Bool {
        get { defaults.bool(forKey: "didOnboard") }
        set { defaults.set(newValue, forKey: "didOnboard") }
    }

    private func notify() {
        NotificationCenter.default.post(name: SettingsStore.didChange, object: nil)
    }
}
