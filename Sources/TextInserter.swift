import AppKit
import ApplicationServices
import Foundation

enum PasteOutcome: String {
    case pasted      // Cmd+V posted (and verified when possible)
    case inserted    // inserted via Accessibility API
    case typed       // typed as Unicode key events (fallback)
    case copiedOnly  // no permission / failed; text stays on the clipboard
}

/// Pastes text into the focused app. The transcript stays on the clipboard as a fallback.
/// Order: Cmd+V (verified through the focused AX element when readable) → AX selected-text insert →
/// Unicode typing. The last two cover terminals and apps that ignore synthetic Cmd+V.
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

    static func paste(_ text: String, completion: @escaping (PasteOutcome) -> Void) {
        guard !text.isEmpty else {
            completion(.copiedOnly)
            return
        }
        copyToClipboard(text)
        guard AXIsProcessTrusted() else {
            completion(.copiedOnly)
            return
        }
        let mode = ProcessInfo.processInfo.environment["SNOOPY_PASTE_MODE"]
        if mode == "type" {
            completion(typeText(text) ? .typed : .copiedOnly)
            return
        }
        if mode == "ax" {
            if let element = focusedElement(), insertViaAccessibility(text, into: element) {
                completion(.inserted)
            } else {
                completion(.copiedOnly)
            }
            return
        }

        let element = focusedElement()
        let before = element.flatMap(readValue)
        postCmdV()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            let after = element.flatMap(readValue)
            if before == nil || (after != nil && after != before) {
                completion(.pasted)
                return
            }
            // Cmd+V did not change the focused field: try AX insertion, then Unicode typing.
            if let element, insertViaAccessibility(text, into: element) {
                completion(.inserted)
                return
            }
            completion(typeText(text) ? .typed : .copiedOnly)
        }
    }

    // MARK: - Accessibility helpers

    private static func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value else { return nil }
        return (value as! AXUIElement)
    }

    private static func readValue(_ element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success else { return nil }
        if let string = value as? String { return string }
        if let attributed = value as? NSAttributedString { return attributed.string }
        return nil
    }

    private static func insertViaAccessibility(_ text: String, into element: AXUIElement) -> Bool {
        AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFTypeRef) == .success
    }

    // MARK: - Typing fallback

    @discardableResult
    static func typeText(_ text: String) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        let units = Array(text.utf16)
        guard !units.isEmpty else { return true }
        var index = 0
        while index < units.count {
            let chunk = Array(units[index..<min(index + 12, units.count)])
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else { return false }
            down.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
            up.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            index += chunk.count
            usleep(1200)
        }
        return true
    }

    // MARK: - Cmd+V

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
