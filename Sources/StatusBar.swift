import AppKit
import Foundation

final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private var recording = false
    private var secureInput = false

    func setup() {
        if let button = statusItem.button {
            button.image = symbol("waveform")
            button.toolTip = "Snoopy"
        }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    func setRecording(_ value: Bool) {
        recording = value
        refreshIcon()
    }

    func setSecureInput(_ value: Bool) {
        secureInput = value
        refreshIcon()
        statusItem.button?.toolTip = value ? "Snoopy — xavfsiz matn maydoni faol" : "Snoopy"
    }

    private func refreshIcon() {
        let name: String
        if recording {
            name = "mic.fill"
        } else if secureInput {
            name = "lock.fill"
        } else {
            name = "waveform"
        }
        statusItem.button?.image = symbol(name)
    }

    private func symbol(_ name: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Snoopy")?.withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }

    func menuWillOpen(_ menu: NSMenu) {
        rebuild()
    }

    private func rebuild() {
        menu.removeAllItems()

        let header = NSMenuItem(title: "Snoopy", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let settings = NSMenuItem(title: "Sozlamalar…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let history = NSMenuItem(title: "Tarix…", action: #selector(openHistory), keyEquivalent: "")
        history.target = self
        menu.addItem(history)

        let updates = NSMenuItem(title: "Yangilanishni tekshirish…", action: #selector(checkUpdates), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)

        menu.addItem(.separator())

        let hotkeyItem = NSMenuItem(title: "Klaviatura", action: nil, keyEquivalent: "")
        let hotkeyMenu = NSMenu()
        for choice in [HotkeyChoice.rightOption, .fn] {
            let item = NSMenuItem(title: choice.title, action: #selector(selectHotkey(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.rawValue
            item.state = SettingsStore.shared.hotkey == choice ? .on : .off
            hotkeyMenu.addItem(item)
        }
        hotkeyItem.submenu = hotkeyMenu
        menu.addItem(hotkeyItem)

        let languageItem = NSMenuItem(title: "Til", action: nil, keyEquivalent: "")
        let languageMenu = NSMenu()
        for mode in LanguageMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = SettingsStore.shared.language == mode ? .on : .off
            languageMenu.addItem(item)
        }
        languageItem.submenu = languageMenu
        menu.addItem(languageItem)

        menu.addItem(.separator())

        let copyItem = NSMenuItem(title: "Oxirgi matnni nusxalash", action: #selector(copyLast), keyEquivalent: "")
        copyItem.target = self
        copyItem.isEnabled = AppState.shared.hasLastText
        menu.addItem(copyItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Chiqish", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func openSettings() {
        AppState.shared.showSettings()
    }

    @objc private func openHistory() {
        AppState.shared.showHistory()
    }

    @objc private func checkUpdates() {
        UpdateChecker.shared.check(manual: true)
    }

    @objc private func selectHotkey(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let choice = HotkeyChoice(rawValue: raw) {
            SettingsStore.shared.hotkey = choice
        }
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = LanguageMode(rawValue: raw) {
            SettingsStore.shared.language = mode
        }
    }

    @objc private func copyLast() {
        AppState.shared.copyLast()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
