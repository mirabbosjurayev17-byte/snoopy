import AppKit
import ApplicationServices
import Foundation

/// Pastes text into the focused app (clipboard + Cmd+V).
/// The transcript stays on the clipboard as a fallback, so it is never lost if Cmd+V cannot reach the target app.
enum TextInserter {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    static func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    static func copyToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Returns true if Cmd+V was posted, false if Accessibility is missing (text stays on the clipboard).
    @discardableResult
    static func paste(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        copyToClipboard(text)
        guard AXIsProcessTrusted() else {
            return false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
            postCmdV()
        }
        return true
    }

    private static func postCmdV() {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
            up.post(tap: .cghidEventTap)
        }
    }
}
