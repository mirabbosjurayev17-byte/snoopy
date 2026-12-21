import AppKit
import Foundation

/// Listens for the global push-to-talk key (Fn or right Option).
final class HotKeyMonitor {
    var onPress: (() -> Void)?
    var onRelease: ((TimeInterval) -> Void)?
    var onCancel: (() -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var keyIsDown = false
    private var pressTimestamp: TimeInterval = 0

    func start() {
        stop()
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
            return event
        }
    }

    func stop() {
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
        if let m = localMonitor { NSEvent.removeMonitor(m) }
        globalMonitor = nil
        localMonitor = nil
        keyIsDown = false
    }

    private var choice: HotkeyChoice { SettingsStore.shared.hotkey }

    private func isTriggerKey(_ event: NSEvent) -> Bool {
        switch choice {
        case .fn: return event.keyCode == 63
        case .rightOption: return event.keyCode == 61
        }
    }

    private func handle(_ event: NSEvent) {
        if event.type == .keyDown {
            if event.keyCode == 53 { // Esc cancels an active dictation
                DispatchQueue.main.async { [weak self] in self?.onCancel?() }
            }
            return
        }
        guard event.type == .flagsChanged, isTriggerKey(event) else { return }
        // Each flagsChanged for the trigger key toggles its state (robust even if the other
        // Option key or Fn is held at the same time).
        keyIsDown.toggle()
        if keyIsDown {
            pressTimestamp = event.timestamp
            DispatchQueue.main.async { [weak self] in self?.onPress?() }
        } else {
            let held = max(0, event.timestamp - pressTimestamp)
            DispatchQueue.main.async { [weak self] in self?.onRelease?(held) }
        }
    }
}
