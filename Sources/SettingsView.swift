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
    }
}

// MARK: - Settings

struct SettingsView: View {
    // Explicit State storage keeps CLI-tools builds working without SwiftUIMacros.
    private var _hotkey = State(initialValue: SettingsStore.shared.hotkey)
    private var hotkey: HotkeyChoice { get { _hotkey.wrappedValue } nonmutating set { _hotkey.wrappedValue = newValue } }
    private var _language = State(initialValue: SettingsStore.shared.language)
    private var language: LanguageMode { get { _language.wrappedValue } nonmutating set { _language.wrappedValue = newValue } }
    private var _replacements = State(initialValue: SettingsStore.shared.replacements)
    private var replacements: String { get { _replacements.wrappedValue } nonmutating set { _replacements.wrappedValue = newValue } }
    private var _soundEnabled = State(initialValue: SettingsStore.shared.soundEnabled)
    private var soundEnabled: Bool { get { _soundEnabled.wrappedValue } nonmutating set { _soundEnabled.wrappedValue = newValue } }
    private var _soundStyle = State(initialValue: SettingsStore.shared.soundStyle)
    private var soundStyle: SoundStyle { get { _soundStyle.wrappedValue } nonmutating set { _soundStyle.wrappedValue = newValue } }
    private var _hapticEnabled = State(initialValue: SettingsStore.shared.hapticEnabled)
    private var hapticEnabled: Bool { get { _hapticEnabled.wrappedValue } nonmutating set { _hapticEnabled.wrappedValue = newValue } }
    private var _smartFormatting = State(initialValue: SettingsStore.shared.smartFormatting)
    private var smartFormatting: Bool { get { _smartFormatting.wrappedValue } nonmutating set { _smartFormatting.wrappedValue = newValue } }
    private var _fastMode = State(initialValue: SettingsStore.shared.fastMode)
    private var fastMode: Bool { get { _fastMode.wrappedValue } nonmutating set { _fastMode.wrappedValue = newValue } }
    private var _powerSaver = State(initialValue: SettingsStore.shared.powerSaver)
    private var powerSaver: Bool { get { _powerSaver.wrappedValue } nonmutating set { _powerSaver.wrappedValue = newValue } }
    private var _micUID = State(initialValue: SettingsStore.shared.microphoneUID)
    private var micUID: String { get { _micUID.wrappedValue } nonmutating set { _micUID.wrappedValue = newValue } }
    private var _inputs = State<[AudioInputDevice]>(initialValue: [])
    private var inputs: [AudioInputDevice] { get { _inputs.wrappedValue } nonmutating set { _inputs.wrappedValue = newValue } }
    private var _hudPosition = State(initialValue: SettingsStore.shared.hudPosition)
    private var hudPosition: HUDPosition { get { _hudPosition.wrappedValue } nonmutating set { _hudPosition.wrappedValue = newValue } }
    private var _hudOpacity = State(initialValue: SettingsStore.shared.hudOpacity)
    private var hudOpacity: Double { get { _hudOpacity.wrappedValue } nonmutating set { _hudOpacity.wrappedValue = newValue } }
    private var _hudFontSize = State(initialValue: SettingsStore.shared.hudFontSize)
    private var hudFontSize: Double { get { _hudFontSize.wrappedValue } nonmutating set { _hudFontSize.wrappedValue = newValue } }
    private var _retentionDays = State(initialValue: SettingsStore.shared.historyRetentionDays)
    private var retentionDays: Int { get { _retentionDays.wrappedValue } nonmutating set { _retentionDays.wrappedValue = newValue } }
    private var _updateChannel = State(initialValue: SettingsStore.shared.updateChannel)
    private var updateChannel: UpdateChannel { get { _updateChannel.wrappedValue } nonmutating set { _updateChannel.wrappedValue = newValue } }
    private var _micOK = State(initialValue: AudioRecorder.microphoneAuthorized)
    private var micOK: Bool { get { _micOK.wrappedValue } nonmutating set { _micOK.wrappedValue = newValue } }
    private var _axOK = State(initialValue: TextInserter.isTrusted)
    private var axOK: Bool { get { _axOK.wrappedValue } nonmutating set { _axOK.wrappedValue = newValue } }
    private var _fnConflict = State(initialValue: SettingsView.fnKeyTriggersSystemAction())
    private var fnConflict: Bool { get { _fnConflict.wrappedValue } nonmutating set { _fnConflict.wrappedValue = newValue } }
    private var _launchAtLogin = State(initialValue: LaunchAtLogin.isEnabled)
    private var launchAtLogin: Bool { get { _launchAtLogin.wrappedValue } nonmutating set { _launchAtLogin.wrappedValue = newValue } }
    private var _loginError = State<String?>(initialValue: nil)
    private var loginError: String? { get { _loginError.wrappedValue } nonmutating set { _loginError.wrappedValue = newValue } }

    init() {}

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
    private var replacementsBinding: Binding<String> { Binding(get: { replacements }, set: { replacements = $0; SettingsStore.shared.replacements = $0 }) }
    private var soundBinding: Binding<Bool> { Binding(get: { soundEnabled }, set: { soundEnabled = $0; SettingsStore.shared.soundEnabled = $0 }) }
    private var soundStyleBinding: Binding<SoundStyle> { Binding(get: { soundStyle }, set: { soundStyle = $0; SettingsStore.shared.soundStyle = $0 }) }
    private var hapticBinding: Binding<Bool> { Binding(get: { hapticEnabled }, set: { hapticEnabled = $0; SettingsStore.shared.hapticEnabled = $0 }) }
    private var smartBinding: Binding<Bool> { Binding(get: { smartFormatting }, set: { smartFormatting = $0; SettingsStore.shared.smartFormatting = $0 }) }
    private var fastBinding: Binding<Bool> { Binding(get: { fastMode }, set: { fastMode = $0; SettingsStore.shared.fastMode = $0 }) }
    private var powerSaverBinding: Binding<Bool> { Binding(get: { powerSaver }, set: { powerSaver = $0; SettingsStore.shared.powerSaver = $0 }) }
    private var micUIDBinding: Binding<String> { Binding(get: { micUID }, set: { micUID = $0; SettingsStore.shared.microphoneUID = $0 }) }
    private var hudPositionBinding: Binding<HUDPosition> { Binding(get: { hudPosition }, set: { hudPosition = $0; SettingsStore.shared.hudPosition = $0 }) }
    private var hudOpacityBinding: Binding<Double> { Binding(get: { hudOpacity }, set: { hudOpacity = $0; SettingsStore.shared.hudOpacity = $0 }) }
    private var hudFontSizeBinding: Binding<Double> { Binding(get: { hudFontSize }, set: { hudFontSize = $0; SettingsStore.shared.hudFontSize = $0 }) }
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
            HStack(spacing: 10) {
                Text("Signal turi").font(.system(size: 12.5))
                Picker("", selection: soundStyleBinding) {
                    ForEach(SoundStyle.allCases, id: \.self) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 170)
                Button("Tinglash") { SoundPlayer.shared.preview() }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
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
            toggleRow("Batareyada 2 thread (aniqlik rejimi saqlanadi)", isOn: powerSaverBinding)
        }
    }

    private var dictionarySection: some View {
        section("Lugʻat") {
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
            Text("Faqat aniq almashtirish qoidalari — har bir qatorda: notoʻgʻri = toʻgʻri. TinyASR qoʻshimcha context biasing olmaydi.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
        }
    }

    private var systemSection: some View {
        section("Tizim") {
            toggleRow("Kompyuter ochilganda ishga tushish", isOn: _launchAtLogin.projectedValue)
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
    private var _query = State(initialValue: "")
    private var query: String { get { _query.wrappedValue } nonmutating set { _query.wrappedValue = newValue } }
    private var _scope = State<Scope>(initialValue: .all)
    private var scope: Scope { get { _scope.wrappedValue } nonmutating set { _scope.wrappedValue = newValue } }
    private var _tagFilter = State<String?>(initialValue: nil)
    private var tagFilter: String? { get { _tagFilter.wrappedValue } nonmutating set { _tagFilter.wrappedValue = newValue } }
    private var _editingTagsFor = State<HistoryEntry?>(initialValue: nil)
    private var editingTagsFor: HistoryEntry? { get { _editingTagsFor.wrappedValue } nonmutating set { _editingTagsFor.wrappedValue = newValue } }
    private var _tagDraft = State(initialValue: "")
    private var tagDraft: String { get { _tagDraft.wrappedValue } nonmutating set { _tagDraft.wrappedValue = newValue } }
    private var _editingEntry = State<HistoryEntry?>(initialValue: nil)
    private var editingEntry: HistoryEntry? { get { _editingEntry.wrappedValue } nonmutating set { _editingEntry.wrappedValue = newValue } }
    private var _showClearConfirm = State(initialValue: false)
    private var showClearConfirm: Bool { get { _showClearConfirm.wrappedValue } nonmutating set { _showClearConfirm.wrappedValue = newValue } }
    private var _toast = State<String?>(initialValue: nil)
    private var toast: String? { get { _toast.wrappedValue } nonmutating set { _toast.wrappedValue = newValue } }
    private var _toastWork = State<DispatchWorkItem?>(initialValue: nil)
    private var toastWork: DispatchWorkItem? { get { _toastWork.wrappedValue } nonmutating set { _toastWork.wrappedValue = newValue } }

    init() {}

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
                TextField("Qidirish…", text: _query.projectedValue)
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
                Picker("", selection: _scope.projectedValue) {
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
                                onEdit: { editingEntry = entry },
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
        .alert("Hammasini oʻchirasizmi?", isPresented: _showClearConfirm.projectedValue) {
            Button("Bekor qilish", role: .cancel) {}
            Button("Oʻchirish", role: .destructive) { store.clearHistory() }
        } message: {
            Text("Barcha saqlangan matnlar oʻchiriladi. Bu amalni qaytarib boʻlmaydi.")
        }
        .alert("Teglar", isPresented: Binding(
            get: { editingTagsFor != nil },
            set: { if !$0 { editingTagsFor = nil } }
        )) {
            TextField("vergul bilan: ish, shaxsiy", text: _tagDraft.projectedValue)
            Button("Saqlash") {
                if let entry = editingTagsFor {
                    store.setTags(tagDraft.split(separator: ",").map(String.init), for: entry.id)
                }
                editingTagsFor = nil
            }
            Button("Bekor qilish", role: .cancel) { editingTagsFor = nil }
        }
        .sheet(item: _editingEntry.projectedValue) { entry in
            HistoryEditorSheet(entry: entry)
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
    let onEdit: () -> Void
    let onToggleFavorite: () -> Void
    let onEditTags: () -> Void
    let onDelete: () -> Void
    private var _hovering = State(initialValue: false)
    private var hovering: Bool { get { _hovering.wrappedValue } nonmutating set { _hovering.wrappedValue = newValue } }
    private var _showRaw = State(initialValue: false)
    private var showRaw: Bool { get { _showRaw.wrappedValue } nonmutating set { _showRaw.wrappedValue = newValue } }

    init(
        entry: HistoryEntry,
        onCopy: @escaping () -> Void,
        onEdit: @escaping () -> Void,
        onToggleFavorite: @escaping () -> Void,
        onEditTags: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.entry = entry
        self.onCopy = onCopy
        self.onEdit = onEdit
        self.onToggleFavorite = onToggleFavorite
        self.onEditTags = onEditTags
        self.onDelete = onDelete
    }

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
                    Button(action: onEdit) {
                        Image(systemName: "pencil").font(.system(size: 11))
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Tahrirlash")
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
            Text(showRaw ? (entry.rawText ?? entry.text) : entry.text)
                .font(.system(size: 12.5))
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            if entry.rawText != nil {
                Button(showRaw ? "Yakuniy matn" : "Xom natija") { showRaw.toggle() }
                    .buttonStyle(.link)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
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

private struct HistoryEditorSheet: View {
    let entry: HistoryEntry
    @ObservedObject private var store = TranscriptStore.shared
    @Environment(\.dismiss) private var dismiss
    private var _text: State<String>
    private var text: String { get { _text.wrappedValue } nonmutating set { _text.wrappedValue = newValue } }
    private var _showRaw = State(initialValue: false)
    private var showRaw: Bool { get { _showRaw.wrappedValue } nonmutating set { _showRaw.wrappedValue = newValue } }

    init(entry: HistoryEntry) {
        self.entry = entry
        _text = State(initialValue: entry.text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Matnni tahrirlash")
                .font(.system(size: 17, weight: .semibold))
            TextEditor(text: _text.projectedValue)
                .font(.system(size: 13))
                .padding(6)
                .frame(minWidth: 460, minHeight: 150)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(0.10), lineWidth: 1))
            if let raw = entry.rawText, raw != entry.text {
                DisclosureGroup(isExpanded: _showRaw.projectedValue) {
                    ScrollView {
                        Text(raw)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(maxHeight: 110)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
                } label: {
                    Text("Xom natija (normalizatsiya va lugʻatdan oldin)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                Button("Bekor qilish") { dismiss() }
                Button("Saqlash") {
                    store.updateText(id: entry.id, text: text)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 520)
    }
}

// MARK: - Diagnostics

struct DiagnosticsView: View {
    private var _report = State(initialValue: Diagnostics.report())
    private var report: String { get { _report.wrappedValue } nonmutating set { _report.wrappedValue = newValue } }
    private var _loggingEnabled = State(initialValue: SettingsStore.shared.loggingEnabled)
    private var loggingEnabled: Bool { get { _loggingEnabled.wrappedValue } nonmutating set { _loggingEnabled.wrappedValue = newValue } }
    private var _updateChannel = State(initialValue: SettingsStore.shared.updateChannel)
    private var updateChannel: UpdateChannel { get { _updateChannel.wrappedValue } nonmutating set { _updateChannel.wrappedValue = newValue } }
    private var _copied = State(initialValue: false)
    private var copied: Bool { get { _copied.wrappedValue } nonmutating set { _copied.wrappedValue = newValue } }
    private var _refreshTick = State(initialValue: 0)
    private var refreshTick: Int { get { _refreshTick.wrappedValue } nonmutating set { _refreshTick.wrappedValue = newValue } }

    init() {}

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
                Toggle("Log yozish (~/Library/Logs/Snoopy.log)", isOn: _loggingEnabled.projectedValue)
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
                    Picker("", selection: _updateChannel.projectedValue) {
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
