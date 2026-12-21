import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum SettingsTab: String {
    case settings
    case history
}

final class WindowModel: ObservableObject {
    @Published var tab: SettingsTab = .settings
}

struct MainWindowView: View {
    @ObservedObject var windowModel: WindowModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $windowModel.tab) {
                Text("Sozlamalar").tag(SettingsTab.settings)
                Text("Tarix").tag(SettingsTab.history)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
            .padding(.top, 14)
            .padding(.bottom, 10)
            Divider().opacity(0.4)
            if windowModel.tab == .settings {
                SettingsView()
            } else {
                HistoryView()
            }
        }
        .frame(width: 520, height: 720)
    }
}

// MARK: - Settings

struct SettingsView: View {
    @State private var hotkey: HotkeyChoice = SettingsStore.shared.hotkey
    @State private var language: LanguageMode = SettingsStore.shared.language
    @State private var phrases: String = SettingsStore.shared.phrases
    @State private var replacements: String = SettingsStore.shared.replacements
    @State private var soundEnabled: Bool = SettingsStore.shared.soundEnabled
    @State private var fastMode: Bool = SettingsStore.shared.fastMode
    @State private var micOK = AudioRecorder.microphoneAuthorized
    @State private var axOK = TextInserter.isTrusted
    @State private var fnConflict = SettingsView.fnKeyTriggersSystemAction()
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var loginError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Snoopy")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Ovozdan matnga — toʻliq shu Mac’da.")
                        .font(.system(size: 12))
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
                    .frame(maxWidth: 320, alignment: .leading)
                    Text(languageNote)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                section("Ovoz va tezlik") {
                    Toggle("Ovozli signal (yozuv boshi va oxiri)", isOn: $soundEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12.5))
                    Toggle("Tez rejim (beam 1 — sekinroq Mac’lar uchun)", isOn: $fastMode)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12.5))
                }

                section("Lugʻat") {
                    TextField("Odoo, Shodlik, Toshkent…", text: $phrases)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.primary.opacity(0.09), lineWidth: 1))
                    Text("Tanilishi kerak boʻlgan ismlar, atamalar va brendlar — vergul bilan.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $replacements)
                            .font(.system(size: 12.5, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(height: 70)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.primary.opacity(0.09), lineWidth: 1))
                        if replacements.isEmpty {
                            Text("odov = Odoo\nsnupi = Snoopy")
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 11)
                                .allowsHitTesting(false)
                        }
                    }
                    Text("Almashtirish qoidalari — har bir qatorda: notoʻgʻri = toʻgʻri.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                section("Tizim") {
                    Toggle("Kompyuter ochilganda ishga tushish", isOn: $launchAtLogin)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 12.5))
                        .onChange(of: launchAtLogin) { _, value in
                            do {
                                try LaunchAtLogin.set(value)
                                loginError = nil
                            } catch {
                                launchAtLogin = LaunchAtLogin.isEnabled
                                loginError = "Roʻyxatga qoʻshib boʻlmadi — ilova /Applications da boʻlsin."
                            }
                        }
                    if let loginError {
                        Text(loginError).font(.system(size: 11.5)).foregroundStyle(.orange)
                    }
                    HStack(spacing: 18) {
                        permissionRow("Mikrofon", ok: micOK) { TextInserter.openMicrophoneSettings() }
                        permissionRow("Accessibility", ok: axOK) { TextInserter.openAccessibilitySettings() }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: hotkey) { _, value in SettingsStore.shared.hotkey = value }
        .onChange(of: language) { _, value in SettingsStore.shared.language = value }
        .onChange(of: phrases) { _, value in SettingsStore.shared.phrases = value }
        .onChange(of: replacements) { _, value in SettingsStore.shared.replacements = value }
        .onChange(of: soundEnabled) { _, value in SettingsStore.shared.soundEnabled = value }
        .onChange(of: fastMode) { _, value in SettingsStore.shared.fastMode = value }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
        .onAppear { refreshPermissions() }
    }

    private var languageNote: String {
        switch language {
        case .auto:
            return "Tinylid nutq tilini aniqlaydi: sof inglizcha jumlalar ingliz modelida, qolganlari oʻzbek+rus modelida yoziladi."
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
        VStack(alignment: .leading, spacing: 7) {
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
        launchAtLogin = LaunchAtLogin.isEnabled
    }
}

// MARK: - History

struct HistoryView: View {
    @ObservedObject var store = TranscriptStore.shared
    @State private var query = ""
    @State private var showClearConfirm = false
    @State private var toast: String?
    @State private var toastWork: DispatchWorkItem?

    private var filtered: [(index: Int, text: String)] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.history.enumerated().compactMap { index, text in
            if q.isEmpty || text.localizedCaseInsensitiveContains(q) { return (index, text) }
            return nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                TextField("Qidirish…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 8)

            if store.history.isEmpty {
                Spacer()
                Text("Tarix boʻsh")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer()
            } else if filtered.isEmpty {
                Spacer()
                Text("Topilmadi")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered, id: \.index) { item in
                            HistoryRow(
                                text: item.text,
                                onCopy: {
                                    TextInserter.copyToClipboard(item.text)
                                    flash("Nusxalandi")
                                },
                                onDelete: { store.removeHistory(at: item.index) }
                            )
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 6)
                }
            }

            Divider().opacity(0.4)
            HStack(spacing: 14) {
                Text("\(store.history.count) ta yozuv")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                if let toast {
                    Text(toast)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                }
                Spacer()
                Button("Eksport…") { exportHistory() }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                    .disabled(store.history.isEmpty)
                Button("Hammasini tozalash") { showClearConfirm = true }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                    .foregroundStyle(.red.opacity(0.85))
                    .disabled(store.history.isEmpty)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .alert("Hammasini oʻchirasizmi?", isPresented: $showClearConfirm) {
            Button("Bekor qilish", role: .cancel) {}
            Button("Oʻchirish", role: .destructive) { store.clearHistory() }
        } message: {
            Text("Barcha saqlangan matnlar oʻchiriladi. Bu amalni qaytarib boʻlmaydi.")
        }
    }

    private func flash(_ message: String) {
        toastWork?.cancel()
        toast = message
        let work = DispatchWorkItem { toast = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    private func exportHistory() {
        let panel = NSSavePanel()
        panel.title = "Tarixni eksport qilish"
        panel.nameFieldStringValue = "Snoopy-tarix.txt"
        panel.allowedContentTypes = [.plainText, .json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let json = url.pathExtension.lowercased() == "json"
        do {
            try store.exportData(json: json).write(to: url, options: .atomic)
            flash("Eksport qilindi")
        } catch {
            flash("Eksport xatosi")
        }
    }
}

struct HistoryRow: View {
    let text: String
    let onCopy: () -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(text)
                .font(.system(size: 12.5))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            if hovering {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc").font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Nusxalash")
                Button(action: onDelete) {
                    Image(systemName: "trash").font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Oʻchirish")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(hovering ? 0.07 : 0.04)))
        .onHover { hovering = $0 }
    }
}

// MARK: - Window

final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let model = WindowModel()

    func show(tab: SettingsTab) {
        model.tab = tab
        if window == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 720),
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
            win.contentView = NSHostingView(rootView: MainWindowView(windowModel: model))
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
