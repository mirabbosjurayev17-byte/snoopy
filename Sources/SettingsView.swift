import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum SettingsTab: String {
    case settings
    case history
    case diagnostics
}

final class WindowModel: ObservableObject {
    @Published var tab: SettingsTab = .settings
}

struct MainWindowView: View {
    @ObservedObject var windowModel: WindowModel
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $windowModel.tab) {
                Text("Sozlamalar").tag(SettingsTab.settings)
                Text("Tarix").tag(SettingsTab.history)
                Text("Diagnostika").tag(SettingsTab.diagnostics)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 300)
            .padding(.top, 14)
            .padding(.bottom, 10)
            Divider().opacity(0.4)
            Group {
                switch windowModel.tab {
                case .settings: SettingsView()
                case .history: HistoryView()
                case .diagnostics: DiagnosticsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 560, height: 760)
        .overlay(alignment: .bottom) {
            if isTargeted {
                Text("Audio/video faylni transkripsiya qilish uchun tashlang")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.accentColor.opacity(0.92)))
                    .foregroundStyle(.white)
                    .padding(.bottom, 14)
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isTargeted) { providers in
            guard let provider = providers.first,
                  provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return false }
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let u = item as? URL {
                    url = u
                } else if let s = item as? String {
                    url = URL(string: s)
                }
                guard let url else { return }
                DispatchQueue.main.async { AppState.shared.transcribeFile(url: url) }
            }
            return true
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @State private var hotkey: HotkeyChoice = SettingsStore.shared.hotkey
    @State private var language: LanguageMode = SettingsStore.shared.language
    @State private var phrases: String = SettingsStore.shared.phrases
    @State private var replacements: String = SettingsStore.shared.replacements
    @State private var soundEnabled: Bool = SettingsStore.shared.soundEnabled
    @State private var hapticEnabled: Bool = SettingsStore.shared.hapticEnabled
    @State private var smartFormatting: Bool = SettingsStore.shared.smartFormatting
    @State private var fastMode: Bool = SettingsStore.shared.fastMode
    @State private var powerSaver: Bool = SettingsStore.shared.powerSaver
    @State private var micUID: String = SettingsStore.shared.microphoneUID
    @State private var inputs: [AudioInputDevice] = []
    @State private var hudPosition: HUDPosition = SettingsStore.shared.hudPosition
    @State private var hudOpacity: Double = SettingsStore.shared.hudOpacity
    @State private var hudFontSize: Double = SettingsStore.shared.hudFontSize
    @State private var aiCleanupEnabled: Bool = SettingsStore.shared.aiCleanupEnabled
    @State private var aiDownloading = false
    @State private var aiStatusMessage: String?
    @State private var retentionDays: Int = SettingsStore.shared.historyRetentionDays
    @State private var updateChannel: UpdateChannel = SettingsStore.shared.updateChannel
    @State private var micOK = AudioRecorder.microphoneAuthorized
    @State private var axOK = TextInserter.isTrusted
    @State private var fnConflict = SettingsView.fnKeyTriggersSystemAction()
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var loginError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerSection
                keyboardSection
                languageSection
                microphoneSection
                hudSection
                soundSection
                speedSection
                dictionarySection
                aiSection
                systemSection
                updatesSection
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
        .onAppear { refresh() }
    }


    // MARK: Bindings (write through to SettingsStore immediately)

    private var hotkeyBinding: Binding<HotkeyChoice> { Binding(get: { hotkey }, set: { hotkey = $0; SettingsStore.shared.hotkey = $0 }) }
    private var languageBinding: Binding<LanguageMode> { Binding(get: { language }, set: { language = $0; SettingsStore.shared.language = $0 }) }
    private var phrasesBinding: Binding<String> { Binding(get: { phrases }, set: { phrases = $0; SettingsStore.shared.phrases = $0 }) }
    private var replacementsBinding: Binding<String> { Binding(get: { replacements }, set: { replacements = $0; SettingsStore.shared.replacements = $0 }) }
    private var soundBinding: Binding<Bool> { Binding(get: { soundEnabled }, set: { soundEnabled = $0; SettingsStore.shared.soundEnabled = $0 }) }
    private var hapticBinding: Binding<Bool> { Binding(get: { hapticEnabled }, set: { hapticEnabled = $0; SettingsStore.shared.hapticEnabled = $0 }) }
    private var smartBinding: Binding<Bool> { Binding(get: { smartFormatting }, set: { smartFormatting = $0; SettingsStore.shared.smartFormatting = $0 }) }
    private var fastBinding: Binding<Bool> { Binding(get: { fastMode }, set: { fastMode = $0; SettingsStore.shared.fastMode = $0 }) }
    private var powerSaverBinding: Binding<Bool> { Binding(get: { powerSaver }, set: { powerSaver = $0; SettingsStore.shared.powerSaver = $0 }) }
    private var micUIDBinding: Binding<String> { Binding(get: { micUID }, set: { micUID = $0; SettingsStore.shared.microphoneUID = $0 }) }
    private var hudPositionBinding: Binding<HUDPosition> { Binding(get: { hudPosition }, set: { hudPosition = $0; SettingsStore.shared.hudPosition = $0 }) }
    private var hudOpacityBinding: Binding<Double> { Binding(get: { hudOpacity }, set: { hudOpacity = $0; SettingsStore.shared.hudOpacity = $0 }) }
    private var hudFontSizeBinding: Binding<Double> { Binding(get: { hudFontSize }, set: { hudFontSize = $0; SettingsStore.shared.hudFontSize = $0 }) }
    private var aiCleanupBinding: Binding<Bool> { Binding(get: { aiCleanupEnabled }, set: { aiCleanupEnabled = $0; SettingsStore.shared.aiCleanupEnabled = $0 }) }
    private var retentionBinding: Binding<Int> { Binding(get: { retentionDays }, set: { retentionDays = $0; SettingsStore.shared.historyRetentionDays = $0 }) }
    private var updateChannelBinding: Binding<UpdateChannel> { Binding(get: { updateChannel }, set: { updateChannel = $0; SettingsStore.shared.updateChannel = $0 }) }

    // MARK: Sections

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Snoopy").font(.system(size: 22, weight: .semibold))
            Text("Ovozdan matnga — toʻliq shu Mac’da.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var keyboardSection: some View {
        section("Klaviatura") {
            Picker("", selection: hotkeyBinding) {
                ForEach([HotkeyChoice.rightOption, .fn], id: \.self) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(hotkeyHint)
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
    }

    private var hotkeyHint: String {
        hotkey == .rightOption
            ? "Oʻng ⌥ ni ushlab gapiring yoki bir marta bosing."
            : "Fn ni ushlab gapiring yoki bir marta bosing. System Settings → Keyboard → «Press 🌐 key to» → Do Nothing qilib qoʻyilishi shart."
    }

    private var languageSection: some View {
        section("Til") {
            Picker("", selection: languageBinding) {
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
    }

    private var microphoneSection: some View {
        section("Mikrofon") {
            Picker("", selection: micUIDBinding) {
                Text("Tizim default").tag("")
                ForEach(inputs) { device in
                    Text("\(device.name) — \(Int(device.sampleRate)) Hz").tag(device.uid)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: 340, alignment: .leading)
            if let current = inputs.first(where: { $0.uid == micUID }) ?? inputs.first(where: { $0.id == AudioDevices.defaultInputID() }) {
                Text("Hozir: \(current.name) — \(Int(current.sampleRate)) Hz, \(current.channels) kanal")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var hudSection: some View {
        section("HUD") {
            Picker("", selection: hudPositionBinding) {
                ForEach(HUDPosition.allCases, id: \.self) { pos in
                    Text(pos.title).tag(pos)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: 260, alignment: .leading)
            HStack(spacing: 10) {
                Text("Shaffoflik").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
                Slider(value: hudOpacityBinding, in: 0.55...1.0).frame(width: 180)
                Text("\(Int(hudOpacity * 100))%").font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit()
            }
            HStack(spacing: 10) {
                Text("Shrift").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
                Slider(value: hudFontSizeBinding, in: 12...20, step: 1).frame(width: 180)
                Text("\(Int(hudFontSize)) pt").font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private var soundSection: some View {
        section("Ovoz, tebranish va formatlash") {
            toggleRow("Ovozli signal (yozuv boshi va oxiri)", isOn: soundBinding)
            toggleRow("Tebranish (trackpad)", isOn: hapticBinding)
            toggleRow("Ovozli buyruqlar va smart formatlash", isOn: smartBinding)
            Text("«vergul», «nuqta», «yangi qator», «oʻchir», raqamlar («ikki yuz ellik ming» → 250 000).")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
    }

    private var speedSection: some View {
        section("Tezlik va quvvat") {
            toggleRow("Tez rejim (beam 1 — sekinroq Mac’lar uchun)", isOn: fastBinding)
            toggleRow("Batareyada tejamkor rejim (low_cpu + beam 1)", isOn: powerSaverBinding)
        }
    }

    private var dictionarySection: some View {
        section("Lugʻat") {
            TextField("Odoo, Shodlik, Toshkent…", text: phrasesBinding)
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
                TextEditor(text: replacementsBinding)
                    .font(.system(size: 12.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 66)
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
    }

    private var aiSection: some View {
        section("AI tozalash (lokal)") {
            toggleRow("AI tozalash — filler va takrorlarni tozalash", isOn: aiCleanupBinding)
            aiCleanupControls
            Text("Kichik lokal model (Qwen 0.5B, ~490 MB) llama.cpp orqali ishlaydi. Internet talab qilmaydi, hech narsa bulutga chiqmaydi.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var systemSection: some View {
        section("Tizim") {
            toggleRow("Kompyuter ochilganda ishga tushish", isOn: $launchAtLogin)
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
            HStack(spacing: 10) {
                Text("Tarixni saqlash").font(.system(size: 12.5))
                Picker("", selection: retentionBinding) {
                    Text("Doim").tag(0)
                    Text("7 kun").tag(7)
                    Text("30 kun").tag(30)
                    Text("90 kun").tag(90)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 100)
            }
            Button("Onboardingni qayta ochish") { AppState.shared.showOnboarding() }
                .buttonStyle(.link)
                .font(.system(size: 12))
            HStack(spacing: 18) {
                permissionRow("Mikrofon", ok: micOK) { TextInserter.openMicrophoneSettings() }
                permissionRow("Accessibility", ok: axOK) { TextInserter.openAccessibilitySettings() }
            }
            .padding(.top, 2)
        }
    }

    private var updatesSection: some View {
        section("Yangilanishlar") {
            HStack(spacing: 10) {
                Text("Kanal").font(.system(size: 12.5))
                Picker("", selection: updateChannelBinding) {
                    ForEach(UpdateChannel.allCases, id: \.self) { channel in
                        Text(channel.title).tag(channel)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
                Button("Tekshirish") { UpdateChecker.shared.check(manual: true) }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
        }
    }

    // MARK: Helpers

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
    private var aiCleanupControls: some View {
        let hasLlama = AICleanup.shared.hasLlama
        let hasModel = AICleanup.shared.hasModel
        if !hasLlama {
            Text("llama-completion topilmadi — `brew install llama.cpp` bilan oʻrnating.")
                .font(.system(size: 11.5))
                .foregroundStyle(.orange)
        } else if !hasModel {
            HStack(spacing: 10) {
                if aiDownloading {
                    Text("Model yuklanmoqda (~490 MB)…").font(.system(size: 11.5)).foregroundStyle(.secondary)
                } else {
                    Button("Modelni yuklab olish (~490 MB)") {
                        aiDownloading = true
                        aiStatusMessage = nil
                        AICleanup.shared.downloadModel { ok in
                            aiDownloading = false
                            aiStatusMessage = ok ? "Model tayyor" : "Yuklab boʻlmadi — internetni tekshiring"
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                if let aiStatusMessage {
                    Text(aiStatusMessage).font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
            }
        } else {
            HStack(spacing: 10) {
                Text("Qwen 0.5B tayyor").font(.system(size: 11.5)).foregroundStyle(.secondary)
                Button("Modelni oʻchirish") {
                    AICleanup.shared.removeModel()
                    aiStatusMessage = "Model oʻchirildi"
                }
                .buttonStyle(.link)
                .font(.system(size: 11.5))
            }
        }
    }

    @ViewBuilder
    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 12.5))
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

    static func fnKeyTriggersSystemAction() -> Bool {
        let value = UserDefaults.standard.object(forKey: "AppleFnUsageType") as? Int ?? 2
        return value != 0
    }

    private func refresh() {
        micOK = AudioRecorder.microphoneAuthorized
        axOK = TextInserter.isTrusted
        fnConflict = SettingsView.fnKeyTriggersSystemAction()
        launchAtLogin = LaunchAtLogin.isEnabled
        inputs = AudioDevices.inputs()
        aiCleanupEnabled = SettingsStore.shared.aiCleanupEnabled
    }
}

// MARK: - History

struct HistoryView: View {
    enum Scope: String, CaseIterable {
        case all = "Barchasi"
        case today = "Bugun"
        case week = "Hafta"
        case favorites = "Sevimlilar"
    }

    @ObservedObject var store = TranscriptStore.shared
    @State private var query = ""
    @State private var scope: Scope = .all
    @State private var tagFilter: String?
    @State private var editingTagsFor: HistoryEntry?
    @State private var tagDraft = ""
    @State private var showClearConfirm = false
    @State private var toast: String?
    @State private var toastWork: DispatchWorkItem?

    private var filtered: [HistoryEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date()
        return store.history.filter { entry in
            if scope == .favorites && !entry.isFavorite { return false }
            if scope == .today {
                guard let date = entry.date, Calendar.current.isDateInToday(date) else { return false }
            }
            if scope == .week {
                guard let date = entry.date, date > now.addingTimeInterval(-7 * 86400) else { return false }
            }
            if let tag = tagFilter, !entry.tags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) { return false }
            if !q.isEmpty && !entry.text.localizedCaseInsensitiveContains(q) { return false }
            return true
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
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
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

            HStack(spacing: 10) {
                Picker("", selection: $scope) {
                    ForEach(Scope.allCases, id: \.self) { s in Text(s.rawValue).tag(s) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 260)
                Spacer()
                if !store.allTags().isEmpty {
                    Menu {
                        Button("Barcha teglar") { tagFilter = nil }
                        ForEach(store.allTags(), id: \.self) { tag in
                            Button(tag) { tagFilter = tag }
                        }
                    } label: {
                        Text(tagFilter.map { "#\($0)" } ?? "Teglar")
                            .font(.system(size: 12))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)

            if store.history.isEmpty {
                Spacer()
                Text("Tarix boʻsh").font(.system(size: 13)).foregroundStyle(.secondary)
                Spacer()
            } else if filtered.isEmpty {
                Spacer()
                Text("Topilmadi").font(.system(size: 13)).foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered) { entry in
                            HistoryRow(
                                entry: entry,
                                onCopy: {
                                    TextInserter.copyToClipboard(entry.text)
                                    flash("Nusxalandi")
                                },
                                onToggleFavorite: { store.toggleFavorite(id: entry.id) },
                                onEditTags: {
                                    tagDraft = entry.tags.joined(separator: ", ")
                                    editingTagsFor = entry
                                },
                                onDelete: { store.removeHistory(id: entry.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 6)
                }
            }

            Divider().opacity(0.4)
            HStack(spacing: 12) {
                Text("\(store.history.count) ta yozuv")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                if let toast {
                    Text(toast).font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
                Spacer()
                Menu("Eksport…") {
                    Button("Matn (.txt)") { exportHistory(.text) }
                    Button("Markdown (.md)") { exportHistory(.markdown) }
                    Button("JSON (.json)") { exportHistory(.json) }
                }
                .menuStyle(.borderlessButton)
                .font(.system(size: 12))
                .fixedSize()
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
        .alert("Teglar", isPresented: Binding(
            get: { editingTagsFor != nil },
            set: { if !$0 { editingTagsFor = nil } }
        )) {
            TextField("vergul bilan: ish, shaxsiy", text: $tagDraft)
            Button("Saqlash") {
                if let entry = editingTagsFor {
                    store.setTags(tagDraft.split(separator: ",").map(String.init), for: entry.id)
                }
                editingTagsFor = nil
            }
            Button("Bekor qilish", role: .cancel) { editingTagsFor = nil }
        }
    }

    private func flash(_ message: String) {
        toastWork?.cancel()
        toast = message
        let work = DispatchWorkItem { toast = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    private func exportHistory(_ format: ExportFormat) {
        let panel = NSSavePanel()
        panel.title = "Tarixni eksport qilish"
        switch format {
        case .text:
            panel.nameFieldStringValue = "Snoopy-tarix.txt"
            panel.allowedContentTypes = [.plainText]
        case .json:
            panel.nameFieldStringValue = "Snoopy-tarix.json"
            panel.allowedContentTypes = [.json]
        case .markdown:
            panel.nameFieldStringValue = "Snoopy-tarix.md"
            panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        }
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportData(format: format).write(to: url, options: .atomic)
            flash("Eksport qilindi")
        } catch {
            flash("Eksport xatosi")
        }
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry
    let onCopy: () -> Void
    let onToggleFavorite: () -> Void
    let onEditTags: () -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    private var dateText: String {
        guard let date = entry.date else { return "Avvalroq" }
        if Calendar.current.isDateInToday(date) {
            let f = DateFormatter()
            f.timeStyle = .short
            f.dateStyle = .none
            return "Bugun, " + f.string(from: date)
        }
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if entry.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.yellow)
                }
                Text(dateText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                if entry.source == "file" {
                    Text("FAYL").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                } else if entry.source == "recovered" {
                    Text("TIKLANDI").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange.opacity(0.8))
                }
                Spacer()
                if hovering {
                    Button(action: onEditTags) {
                        Image(systemName: "tag").font(.system(size: 11))
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Teglar")
                    Button(action: onCopy) {
                        Image(systemName: "doc.on.doc").font(.system(size: 11))
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Nusxalash")
                    Button(action: onToggleFavorite) {
                        Image(systemName: entry.isFavorite ? "star.fill" : "star").font(.system(size: 11))
                    }
                    .buttonStyle(.plain).foregroundStyle(entry.isFavorite ? .yellow : .secondary).help("Sevimli")
                    Button(action: onDelete) {
                        Image(systemName: "trash").font(.system(size: 11))
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Oʻchirish")
                }
            }
            Text(entry.text)
                .font(.system(size: 12.5))
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            if !entry.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(entry.tags, id: \.self) { tag in
                        Text("#\(tag)")
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(hovering ? 0.07 : 0.04)))
        .onHover { hovering = $0 }
    }
}

// MARK: - Diagnostics

struct DiagnosticsView: View {
    @State private var report = Diagnostics.report()
    @State private var loggingEnabled = SettingsStore.shared.loggingEnabled
    @State private var updateChannel = SettingsStore.shared.updateChannel
    @State private var copied = false
    @State private var refreshTick = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Diagnostika").font(.system(size: 18, weight: .semibold))
                    Spacer()
                    Button("Yangilash") { report = Diagnostics.report() }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                }
                Text(report)
                    .font(.system(size: 10.5, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.04)))
                HStack(spacing: 12) {
                    Button(copied ? "Nusxalandi" : "Diagnostikani nusxalash") {
                        TextInserter.copyToClipboard(Diagnostics.report())
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("Log faylini koʻrsatish") {
                        NSWorkspace.shared.activateFileViewerSelecting([SnoopyLog.fileURL])
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                    .disabled(!FileManager.default.fileExists(atPath: SnoopyLog.fileURL.path))
                    Spacer()
                }
                Divider().opacity(0.4)
                Toggle("Log yozish (~/Library/Logs/Snoopy.log)", isOn: $loggingEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 12.5))
                    .onChange(of: loggingEnabled) { _, value in SettingsStore.shared.loggingEnabled = value }
                Text("Logda matn mazmuni saqlanmaydi — faqat hodisalar (davomiylik, belgilar soni, xatolar).")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Logni tozalash") {
                        SnoopyLog.clear()
                        report = Diagnostics.report()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                }
                Divider().opacity(0.4)
                HStack(spacing: 10) {
                    Text("Yangilanish kanali").font(.system(size: 12.5))
                    Picker("", selection: $updateChannel) {
                        ForEach(UpdateChannel.allCases, id: \.self) { channel in
                            Text(channel.title).tag(channel)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 180)
                    .onChange(of: updateChannel) { _, value in SettingsStore.shared.updateChannel = value }
                    Button("Tekshirish") { UpdateChecker.shared.check(manual: true) }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
        }
        .onAppear { report = Diagnostics.report() }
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
                contentRect: NSRect(x: 0, y: 0, width: 560, height: 760),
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
