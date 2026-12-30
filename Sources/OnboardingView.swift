import AppKit
import AVFoundation
import Combine
import SwiftUI

/// First-run interactive onboarding: hotkey choice, permissions, live test field.
final class OnboardingController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var onFinish: (() -> Void)?

    func show(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        if window == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 540),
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
            win.contentView = NSHostingView(rootView: OnboardingView(onDone: { [weak self] in
                self?.finish()
            }))
            win.delegate = self
            window = win
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func finish() {
        SettingsStore.shared.didOnboard = true
        window?.orderOut(nil)
        onFinish?()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        finish()
        return false
    }
}

struct OnboardingView: View {
    let onDone: () -> Void

    // Explicit State storage keeps CLI-tools builds working without SwiftUIMacros.
    private var _step = State(initialValue: 0)
    private var step: Int {
        get { _step.wrappedValue }
        nonmutating set { _step.wrappedValue = newValue }
    }
    private var _hotkey = State(initialValue: SettingsStore.shared.hotkey)
    private var hotkey: HotkeyChoice {
        get { _hotkey.wrappedValue }
        nonmutating set { _hotkey.wrappedValue = newValue }
    }
    private var _testText = State(initialValue: "")
    private var testText: String {
        get { _testText.wrappedValue }
        nonmutating set { _testText.wrappedValue = newValue }
    }
    private var _micOK = State(initialValue: AudioRecorder.microphoneAuthorized)
    private var micOK: Bool {
        get { _micOK.wrappedValue }
        nonmutating set { _micOK.wrappedValue = newValue }
    }
    private var _axOK = State(initialValue: TextInserter.isTrusted)
    private var axOK: Bool {
        get { _axOK.wrappedValue }
        nonmutating set { _axOK.wrappedValue = newValue }
    }
    private var _fnConflict = State(initialValue: SettingsView.fnKeyTriggersSystemAction())
    private var fnConflict: Bool {
        get { _fnConflict.wrappedValue }
        nonmutating set { _fnConflict.wrappedValue = newValue }
    }

    private let timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    init(onDone: @escaping () -> Void) {
        self.onDone = onDone
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index == step ? Color.primary.opacity(0.75) : Color.primary.opacity(0.15))
                        .frame(width: index == step ? 22 : 8, height: 4)
                }
                Spacer()
                Text("\(step + 1) / 3")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Group {
                switch step {
                case 0: hotkeyStep
                case 1: permissionsStep
                default: testStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            HStack {
                if step > 0 {
                    Button("Orqaga") { step -= 1 }
                }
                Spacer()
                if step < 2 {
                    Button("Keyingi") { step += 1 }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Tayyor") { onDone() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(28)
        .frame(width: 480, height: 540)
        .onReceive(timer) { _ in
            micOK = AudioRecorder.microphoneAuthorized
            axOK = TextInserter.isTrusted
            fnConflict = SettingsView.fnKeyTriggersSystemAction()
        }
        .onChange(of: hotkey) { _, value in SettingsStore.shared.hotkey = value }
    }

    // MARK: - Steps

    private var hotkeyStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Snoopy'ga xush kelibsiz")
                .font(.system(size: 24, weight: .semibold))
            Text("Ovozingizni matnga aylantiradi — toʻliq shu Mac’da, internetsiz.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Text("Qaysi tugma bilan gapirasiz?")
                .font(.system(size: 12.5, weight: .medium))
                .padding(.top, 8)
            Picker("", selection: _hotkey.projectedValue) {
                ForEach([HotkeyChoice.rightOption, .fn], id: \.self) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(hotkey == .rightOption
                 ? "Oʻng ⌥ ni ushlab gapiring yoki bir marta bosing (hands-free)."
                 : "Fn ni ushlab gapiring yoki bir marta bosing.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            if hotkey == .fn && fnConflict {
                HStack(spacing: 8) {
                    Text("Diqqat: tizim Globe tugmasini emoji uchun ishlatmoqda — matn paste boʻlmaydi.")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Sozlash") { TextInserter.openKeyboardSettings() }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                }
            }
            Spacer()
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ruxsatlar")
                .font(.system(size: 24, weight: .semibold))
            Text("Snoopy ishlashi uchun ikkita ruxsat kerak. Holat avtomatik yangilanadi.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            permissionCard(
                title: "Mikrofon",
                detail: "Ovozingizni yozib olish uchun.",
                ok: micOK,
                actionTitle: micOK ? nil : "Ruxsat berish",
                action: {
                    if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                        AudioRecorder.requestMicrophone { _ in micOK = AudioRecorder.microphoneAuthorized }
                    } else {
                        TextInserter.openMicrophoneSettings()
                    }
                }
            )
            permissionCard(
                title: "Accessibility",
                detail: "Matnni kursor turgan joyga yozish va hotkey uchun.",
                ok: axOK,
                actionTitle: axOK ? nil : "Sozlamalarni ochish",
                action: {
                    TextInserter.requestAccessibility()
                    TextInserter.openAccessibilitySettings()
                }
            )
            Spacer()
        }
    }

    private var testStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sinab koʻring")
                .font(.system(size: 24, weight: .semibold))
            Text("Kursor shu maydonga qoʻying va \(hotkey.title) ni ushlab biror narsa gapiring.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: _testText.projectedValue)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 110)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.12), lineWidth: 1))
            Text(micOK && axOK ? "Ruxsatlar tayyor." : "Ruxsatlar hali toʻliq emas — oldingi qadamga qaytib bering.")
                .font(.system(size: 11.5))
                .foregroundStyle(micOK && axOK ? Color.secondary : Color.orange)
            Spacer()
        }
    }

    private func permissionCard(title: String, detail: String, ok: Bool, actionTitle: String?, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(ok ? Color.green.opacity(0.85) : Color.orange.opacity(0.9))
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13.5, weight: .medium))
                Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer()
            if ok {
                Text("Tayyor").font(.system(size: 12)).foregroundStyle(.secondary)
            } else if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
    }
}
