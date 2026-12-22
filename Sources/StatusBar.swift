import AppKit
import SwiftUI

final class StatusBarController: NSObject, NSPopoverDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let model = PopoverModel()
    private var recording = false
    private var secureInput = false
    private var settingsObserver: NSObjectProtocol?

    func setup() {
        if let button = statusItem.button {
            button.image = symbol("waveform")
            button.toolTip = "Snoopy"
            button.target = self
            button.action = #selector(togglePopover)
            button.sendAction(on: [.leftMouseUp])
        }
        popover.contentViewController = NSHostingController(rootView: PopoverView(model: model, onClose: { [weak self] in
            self?.closePopover()
        }))
        popover.contentSize = NSSize(width: 330, height: 400)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        settingsObserver = NotificationCenter.default.addObserver(forName: SettingsStore.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.model.language = SettingsStore.shared.language
        }
    }

    func setRecording(_ value: Bool) {
        recording = value
        model.isRecording = value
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

    @objc private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        model.isRecording = recording
        model.language = SettingsStore.shared.language
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showPopoverForTest() {
        showPopover()
    }

    private func closePopover() {
        popover.performClose(nil)
    }
}
