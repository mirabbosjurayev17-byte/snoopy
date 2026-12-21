import AppKit
import SwiftUI

struct SettingsView: View {
    @State private var hotkey: HotkeyChoice = SettingsStore.shared.hotkey
    @State private var language: LanguageMode = SettingsStore.shared.language
    @State private var phrases: String = SettingsStore.shared.phrases
    @State private var micOK = AudioRecorder.microphoneAuthorized
    @State private var axOK = TextInserter.isTrusted
    @State private var fnConflict = SettingsView.fnKeyTriggersSystemAction()

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Snoopy")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("Ovozdan matnga — toʻliq shu Mac’da.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            section("Klaviatura") {
                Picker("", selection: $hotkey) {
                    ForEach([HotkeyChoice.rightOption, .fn], id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(hotkey == .rightOption
                     ? "Oʻng ⌥ ni ushlab gapiring yoki bir marta bosing."
                     : "Fn ni ushlab gapiring yoki bir marta bosing. System Settings → Keyboard → «Press 🌐 key to» → Do Nothing qilib qoʻyilishi shart.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if hotkey == .fn && fnConflict {
                    HStack(spacing: 8) {
                        Text("Tizim Globe tugmasini emoji uchun ishlatmoqda — matn paste boʻlmaydi.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Sozlash") { TextInserter.openKeyboardSettings() }
                            .buttonStyle(.link)
                            .font(.system(size: 11.5))
                    }
                }
            }

            section("Til") {
                Picker("", selection: $language) {
                    ForEach(LanguageMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 280, alignment: .leading)
                Text(languageNote)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            section("Lugʻat") {
                TextField("Odoo, Shodlik, Toshkent…", text: $phrases)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Color.primary.opacity(0.09), lineWidth: 1)
                    )
                Text("Ismlar, atamalar va brendlar — vergul bilan ajrating.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Divider().opacity(0.5)

            HStack(spacing: 18) {
                permissionRow("Mikrofon", ok: micOK) {
                    TextInserter.openMicrophoneSettings()
                }
                permissionRow("Accessibility", ok: axOK) {
                    TextInserter.openAccessibilitySettings()
                }
                Spacer()
            }
        }
        .padding(28)
        .frame(width: 460)
        .onChange(of: hotkey) { _, value in SettingsStore.shared.hotkey = value }
        .onChange(of: language) { _, value in SettingsStore.shared.language = value }
        .onChange(of: phrases) { _, value in SettingsStore.shared.phrases = value }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
        .onAppear {
            refreshPermissions()
        }
    }

    private var languageNote: String {
        switch language {
        case .mixed:
            return "Oʻzbekcha gapirsangiz ham, ruscha va inglizcha soʻzlar asl holida yoziladi."
        case .uzbekLatin:
            return "Faqat oʻzbekcha (lotin). Ruscha soʻzlar lotin harflarida yozilishi mumkin."
        case .uzbekCyrillic:
            return "Oʻzbekcha kirill yozuvida."
        case .english:
            return "Faqat ingliz tili."
        }
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            content()
        }
    }

    @ViewBuilder
    private func permissionRow(_ title: String, ok: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(ok ? Color.green.opacity(0.85) : Color.orange.opacity(0.9))
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            if !ok {
                Button("Ochish", action: action)
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
        }
    }

    /// macOS "Press 🌐 key to" setting: 0 = Do Nothing, 1 = Change Input Source, 2 = Show Emoji (default), 3 = Dictation.
    static func fnKeyTriggersSystemAction() -> Bool {
        let value = UserDefaults.standard.object(forKey: "AppleFnUsageType") as? Int ?? 2
        return value != 0
    }

    private func refreshPermissions() {
        micOK = AudioRecorder.microphoneAuthorized
        axOK = TextInserter.isTrusted
        fnConflict = SettingsView.fnKeyTriggersSystemAction()
    }
}

final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 500),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            win.title = "Snoopy"
            win.titleVisibility = .hidden
            win.titlebarAppearsTransparent = true
            win.isMovableByWindowBackground = true
            win.isReleasedWhenClosed = false
            win.center()
            win.contentView = NSHostingView(rootView: SettingsView())
            win.delegate = self
            window = win
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}
