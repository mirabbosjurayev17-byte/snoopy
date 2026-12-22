import AppKit
import Carbon
import Foundation

final class AppState {
    static let shared = AppState()

    let transcriber = Transcriber()
    let recorder = AudioRecorder()
    let hud = HUDController()
    let hotkeys = HotKeyMonitor()
    private let settingsWindow = SettingsWindowController()
    private let store = TranscriptStore.shared

    weak var statusBar: StatusBarController?

    private(set) var isRecording = false
    private(set) var isLocked = false
    private(set) var isTranscribingFile = false
    private(set) var recentErrors: [String] = []
    private var pressTime: Date?
    private var pendingRelease = false
    private var pendingHeld: TimeInterval = 0
    private var lastText = ""
    private var finishing = false
    private var starting = false
    private var liveText = ""
    private var micStalled = false
    private var recordingStart: Date?
    private var recordingTimer: Timer?

    private var secureTimer: Timer?
    private var secureActive = false
    private var secureAbort = false

    private var selfTest = false
    private var selfTestBuffer: [Float] = []
    private var selfTestIndex = 0
    private var selfTestTimer: Timer?
    private var lastSelfTestPartial = ""
    private var micSamples = 0
    private var micPeak: Float = 0

    private let maxRecordingSeconds: TimeInterval = 360

    var hasLastText: Bool { !lastText.isEmpty }
    var historyItems: [HistoryEntry] { store.history }
    var isSecureInputActive: Bool { secureActive }

    private var journalEnabled: Bool {
        !selfTest || ProcessInfo.processInfo.environment["SNOOPY_SELFTEST_JOURNAL"] == "1"
    }

    // MARK: - Setup

    func setup() {
        lastText = store.history.first?.text ?? ""
        store.purgeOld(retentionDays: SettingsStore.shared.historyRetentionDays)
        transcriber.onUpdate = { [weak self] stable, tail in
            guard let self else { return }
            self.liveText = stable + tail
            if self.journalEnabled && !self.secureActive { self.store.journal(self.liveText) }
            if self.selfTest {
                self.hud.showListening(stable: stable, tail: tail)
                let line = stable + (tail.isEmpty ? "" : " | " + tail)
                if line != self.lastSelfTestPartial {
                    self.lastSelfTestPartial = line
                    print("SNOOPY_SELFTEST_PARTIAL: \(line)")
                }
            } else if self.isRecording {
                self.hud.showListening(stable: stable, tail: tail)
            }
        }
        transcriber.onFinish = { [weak self] text in
            self?.handleFinish(text)
        }
        transcriber.onError = { [weak self] message in
            self?.recordError(message)
            self?.hud.showError(message)
        }
        transcriber.onLanguage = { [weak self] lang in
            guard let self else { return }
            if self.selfTest {
                print("SNOOPY_SELFTEST_LANG: \(lang)")
                fflush(stdout)
            }
            self.hud.setLanguageBadge(Self.badge(for: lang))
        }
        recorder.onChunk = { [weak self] chunk in
            guard let self else { return }
            if self.selfTest {
                self.micSamples += chunk.count
                var peak: Float = 0
                for s in chunk { let a = abs(s); if a > peak { peak = a } }
                if peak > self.micPeak { self.micPeak = peak }
            }
            self.transcriber.push(chunk)
        }
        recorder.onLevel = { [weak self] level in
            DispatchQueue.main.async { self?.hud.setLevel(level) }
        }
        recorder.onError = { [weak self] message in
            self?.recordError(message)
            self?.hud.showError(message)
        }
        recorder.onStalled = { [weak self] in
            guard let self, self.isRecording else { return }
            self.micStalled = true
            self.stopRecording()
        }
        hotkeys.onPress = { [weak self] in self?.handlePress() }
        hotkeys.onRelease = { [weak self] held in self?.handleRelease(held: held) }
        hotkeys.onCancel = { [weak self] in self?.cancel() }
        hotkeys.start()
        transcriber.prepare()
        startSecureInputMonitor()
        NotificationCenter.default.addObserver(forName: SettingsStore.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.store.purgeOld(retentionDays: SettingsStore.shared.historyRetentionDays)
        }
        SnoopyLog.info("app started: version=\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")

        if let recovered = store.recoveredText, !recovered.isEmpty {
            lastText = recovered
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                self?.hud.showHint("Yakunlanmagan matn tiklandi — Tarixda")
            }
        }
    }

    func recordError(_ message: String) {
        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        recentErrors.insert("[\(stamp)] \(message)", at: 0)
        if recentErrors.count > 20 { recentErrors = Array(recentErrors.prefix(20)) }
        SnoopyLog.error(message)
    }

    func showSettings() {
        settingsWindow.show(tab: .settings)
    }

    func showHistory() {
        settingsWindow.show(tab: .history)
    }

    func showDiagnostics() {
        settingsWindow.show(tab: .diagnostics)
    }

    var showOnboardingHandler: (() -> Void)?

    func showOnboarding() {
        showOnboardingHandler?()
    }

    private static func badge(for lang: String) -> String {
        switch lang {
        case "en": return "EN"
        case "uz-Latin-Russian": return "UZ/RU"
        case "uz-Latn": return "UZ"
        case "uz-Cyrl": return "UZ-CYR"
        default: return lang.uppercased()
        }
    }

    // MARK: - Secure input (password fields)

    private func startSecureInputMonitor() {
        secureTimer?.invalidate()
        secureTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            self?.checkSecureInput()
        }
    }

    private func checkSecureInput() {
        let active = IsSecureEventInputEnabled()
        guard active != secureActive else { return }
        secureActive = active
        if active && isRecording {
            secureAbort = true
            stopRecording()
        } else if active && !selfTest {
            hud.showHint("Xavfsiz matn maydoni faol — hotkey ishlamaydi")
        }
        statusBar?.setSecureInput(active)
    }

    // MARK: - Hotkey state machine

    private func handlePress() {
        if isRecording {
            stopRecording()
            return
        }
        guard !finishing, !starting else { return }
        pressTime = Date()
        pendingRelease = false
        pendingHeld = 0
        beginRecording()
    }

    private func handleRelease(held: TimeInterval) {
        if starting {
            pendingRelease = true
            pendingHeld = held
            return
        }
        evaluateRelease(held: held)
    }

    private func evaluateRelease(held: TimeInterval? = nil) {
        guard isRecording, !isLocked else { return }
        let duration = held ?? Date().timeIntervalSince(pressTime ?? Date())
        if duration < 0.30 {
            isLocked = true
        } else {
            stopRecording()
        }
    }

    /// Starts hands-free recording from the UI (menu bar popover "Yozish" button).
    func startFromUI() {
        guard !isRecording, !finishing, !starting else { return }
        pressTime = Date()
        pendingRelease = false
        pendingHeld = 0
        pendingLock = true
        beginRecording()
    }

    func toggleFromUI() {
        if isRecording {
            stopRecording()
        } else {
            startFromUI()
        }
    }

    private var pendingLock = false

    private func beginRecording() {
        starting = true
        AudioRecorder.requestMicrophone { [weak self] granted in
            guard let self else { return }
            self.starting = false
            guard granted else {
                self.pendingLock = false
                self.hud.showHint("Mikrofon ruxsati kerak")
                TextInserter.openMicrophoneSettings()
                return
            }
            if !TextInserter.isTrusted, !UserDefaults.standard.bool(forKey: "axPrompted") {
                UserDefaults.standard.set(true, forKey: "axPrompted")
                TextInserter.requestAccessibility()
            }
            let store = SettingsStore.shared
            let mode = PowerSource.effectiveMode(fastMode: store.fastMode, powerSaver: store.powerSaver)
            self.liveText = ""
            self.micStalled = false
            self.secureAbort = false
            if self.journalEnabled { self.store.clearJournal() }
            self.transcriber.startSession(
                language: store.language.rawValue,
                phrases: store.phraseList,
                replacements: store.replacements,
                beam: mode.beam,
                lowCPU: mode.lowCPU,
                smartFormatting: store.smartFormatting
            )
            do {
                try self.recorder.start()
                self.isRecording = true
                self.isLocked = self.pendingLock
                self.pendingLock = false
                self.recordingStart = Date()
                self.startRecordingTimer()
                self.statusBar?.setRecording(true)
                self.hud.showListening()
                SoundPlayer.shared.playStart()
                self.haptic()
                SnoopyLog.info("recording started: device=\(self.recorder.currentDevice?.name ?? "?") beam=\(mode.beam) lowCPU=\(mode.lowCPU)")
                if self.pendingRelease {
                    let held = self.pendingHeld
                    self.pendingRelease = false
                    self.pendingHeld = 0
                    self.evaluateRelease(held: held)
                }
            } catch {
                self.pendingRelease = false
                self.pendingLock = false
                self.recordError("recorder start failed: \(error.localizedDescription)")
                self.hud.showHint("Mikrofonni ochib boʻlmadi")
            }
        }
    }

    private func stopRecording() {
        guard isRecording else { return }
        recorder.stop()
        let duration = recordingStart.map { Date().timeIntervalSince($0) } ?? 0
        isRecording = false
        isLocked = false
        pendingRelease = false
        stopRecordingTimer()
        statusBar?.setRecording(false)
        finishing = true
        if IsSecureEventInputEnabled() { secureAbort = true }
        SoundPlayer.shared.playStop()
        haptic()
        SnoopyLog.info("recording stopped: duration=\(String(format: "%.1f", duration))s")
        if selfTest {
            print("SNOOPY_MICTEST: samples=\(micSamples) peak=\(micPeak)")
            fflush(stdout)
        }
        hud.showProcessing()
        transcriber.finish()
    }

    private func haptic() {
        guard SettingsStore.shared.hapticEnabled else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }

    private func handleFinish(_ text: String) {
        finishing = false
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if selfTest {
            if ProcessInfo.processInfo.environment["SNOOPY_SELFTEST_AI"] == "1", !trimmed.isEmpty, AICleanup.shared.isAvailable {
                hud.showHint("Tozalanmoqda…")
                AICleanup.shared.clean(trimmed) { [weak self] cleaned in
                    guard let self else { return }
                    let final = cleaned ?? trimmed
                    self.finishSelfTest(final)
                }
            } else {
                finishSelfTest(trimmed)
            }
            return
        }
        liveText = ""
        store.clearJournal()
        guard !trimmed.isEmpty else {
            hud.showHint(micStalled ? "Mikrofon uzildi" : "Hech narsa eshitilmadi")
            micStalled = false
            secureAbort = false
            return
        }
        micStalled = false
        if secureAbort || IsSecureEventInputEnabled() {
            secureAbort = false
            // Never save or paste text dictated into a secure (password) field.
            hud.showHint("Xavfsiz maydon — matn saqlanmadi")
            SnoopyLog.info("dictation discarded: secure input")
            return
        }
        let settings = SettingsStore.shared
        if settings.aiCleanupEnabled && AICleanup.shared.isAvailable {
            hud.showHint("Tozalanmoqda…")
            AICleanup.shared.clean(trimmed) { [weak self] cleaned in
                self?.deliverFinal(cleaned ?? trimmed)
            }
        } else {
            deliverFinal(trimmed)
        }
    }

    private func finishSelfTest(_ trimmed: String) {
        hud.showDone(trimmed)
        if journalEnabled { store.clearJournal() }
        print("SNOOPY_SELFTEST_FINAL: \(trimmed)")
        if ProcessInfo.processInfo.environment["SNOOPY_SELFTEST_PASTE"] == "1", !trimmed.isEmpty {
            TextInserter.paste(trimmed) { outcome in
                print("SNOOPY_SELFTEST_PASTE: outcome=\(outcome.rawValue) trusted=\(TextInserter.isTrusted)")
                fflush(stdout)
            }
        }
        fflush(stdout)
    }

    private func deliverFinal(_ text: String) {
        lastText = text
        store.addHistory(text)
        SnoopyLog.info("dictation finished: chars=\(text.count)")
        TextInserter.paste(text) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .pasted, .inserted, .typed:
                self.hud.showDone(text)
            case .copiedOnly:
                self.hud.showHint("Matn nusxalandi — ⌘V bosing")
            }
        }
    }

    private func cancel() {
        guard isRecording || finishing || selfTest else { return }
        selfTestTimer?.invalidate()
        selfTestTimer = nil
        recorder.stop()
        isRecording = false
        isLocked = false
        pendingRelease = false
        pendingLock = false
        finishing = false
        stopRecordingTimer()
        statusBar?.setRecording(false)
        transcriber.cancel()
        let partial = liveText.trimmingCharacters(in: .whitespacesAndNewlines)
        liveText = ""
        let discard = secureAbort || secureActive
        secureAbort = false
        if journalEnabled {
            if !partial.isEmpty && !discard { store.addHistory(partial) }
            store.clearJournal()
        }
        if !selfTest, journalEnabled, !partial.isEmpty, !discard {
            hud.showHint("Bekor qilindi — matn Tarixda")
        } else {
            hud.hideNow()
        }
    }

    // MARK: - File transcription

    func transcribeFile(url: URL) {
        guard !isRecording else {
            hud.showHint("Avval yozuvni toʻxtating")
            return
        }
        guard !isTranscribingFile else {
            hud.showHint("Fayl allaqachon transkripsiya qilinmoqda")
            return
        }
        isTranscribingFile = true
        hud.showHint("Fayl: \(url.lastPathComponent)…")
        let settings = SettingsStore.shared
        let mode = PowerSource.effectiveMode(fastMode: settings.fastMode, powerSaver: settings.powerSaver)
        let language = settings.language
        let phrases = settings.phraseList
        let replacements = settings.replacements
        let smart = settings.smartFormatting
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let result = try FileTranscriber.transcribe(
                    url: url, language: language, phrases: phrases, replacements: replacements,
                    beam: mode.beam, smartFormatting: smart
                ) { position in
                    DispatchQueue.main.async {
                        self?.hud.showHint("Fayl: \(url.lastPathComponent) — \(Int(position))s")
                    }
                }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isTranscribingFile = false
                    self.lastText = result.text
                    self.store.addHistory(result.text, source: "file")
                    TextInserter.copyToClipboard(result.text)
                    self.hud.showHint("Fayl tayyor — clipboard va Tarixda (\(Int(result.duration))s)")
                    SnoopyLog.info("file transcribed: duration=\(Int(result.duration))s chars=\(result.text.count) lang=\(result.language)")
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isTranscribingFile = false
                    self.recordError("file: \(error.localizedDescription)")
                    self.hud.showHint("Fayl xatosi: \(error.localizedDescription)")
                }
            }
        }
    }

    func chooseAndTranscribeFile() {
        let panel = NSOpenPanel()
        panel.title = "Audio yoki video faylni tanlang"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audio, .movie]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        transcribeFile(url: url)
    }

    // MARK: - Clipboard helpers

    func copyLast() {
        guard !lastText.isEmpty else { return }
        TextInserter.copyToClipboard(lastText)
        hud.showHint("Nusxalandi")
    }

    func copyHistory(_ text: String) {
        TextInserter.copyToClipboard(text)
        hud.showHint("Nusxalandi")
    }

    // MARK: - Recording timer

    private func startRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.recordingTick()
        }
    }

    private func recordingTick() {
        guard isRecording, let start = recordingStart else { return }
        let elapsed = Date().timeIntervalSince(start)
        let minutes = Int(elapsed) / 60
        let seconds = Int(elapsed) % 60
        hud.setElapsed(String(format: "%d:%02d", minutes, seconds))
        if elapsed >= maxRecordingSeconds {
            stopRecording()
        }
    }

    private func stopRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        recordingStart = nil
        hud.setElapsed(nil)
        hud.setLevel(0)
    }

    // MARK: - Self tests (development only)

    func runMicTest(seconds: Double) {
        selfTest = true
        AudioRecorder.requestMicrophone { [weak self] granted in
            guard let self else { return }
            guard granted else {
                print("SNOOPY_MICTEST: microphone permission denied")
                fflush(stdout)
                return
            }
            let env = ProcessInfo.processInfo.environment
            let lang = env["SNOOPY_SELFTEST_LANG"] ?? SettingsStore.shared.language.rawValue
            let store = SettingsStore.shared
            let mode = PowerSource.effectiveMode(fastMode: store.fastMode, powerSaver: store.powerSaver)
            self.transcriber.startSession(
                language: lang, phrases: store.phraseList, replacements: store.replacements,
                beam: mode.beam, lowCPU: mode.lowCPU, smartFormatting: store.smartFormatting
            )
            do {
                try self.recorder.start()
                self.isRecording = true
                self.statusBar?.setRecording(true)
                self.hud.showListening()
                print("SNOOPY_MICTEST: recording \(seconds)s device=\(self.recorder.currentDevice?.name ?? "?")")
                fflush(stdout)
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
                    self?.stopRecording()
                }
            } catch {
                print("SNOOPY_MICTEST: start failed: \(error)")
                fflush(stdout)
            }
        }
    }

    func runSelfTest(path: String) {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), data.count >= 4 else {
            hud.showError("Selftest fayli oʻqilmadi")
            return
        }
        let count = data.count / 4
        var pcm = [Float](repeating: 0, count: count)
        data.withUnsafeBytes { src in
            pcm.withUnsafeMutableBytes { dst in dst.copyMemory(from: src) }
        }
        selfTest = true
        selfTestBuffer = pcm
        selfTestIndex = 0
        let env = ProcessInfo.processInfo.environment
        let lang = env["SNOOPY_SELFTEST_LANG"] ?? SettingsStore.shared.language.rawValue
        let interval = env["SNOOPY_SELFTEST_INTERVAL"].flatMap(Double.init) ?? 0.012
        let chunk = env["SNOOPY_SELFTEST_CHUNK"].flatMap(Int.init) ?? 320
        let store = SettingsStore.shared
        let mode = PowerSource.effectiveMode(fastMode: store.fastMode, powerSaver: store.powerSaver)
        transcriber.startSession(
            language: lang, phrases: store.phraseList, replacements: store.replacements,
            beam: mode.beam, lowCPU: mode.lowCPU, smartFormatting: store.smartFormatting
        )
        hud.showListening()
        selfTestTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if self.selfTestIndex >= self.selfTestBuffer.count {
                timer.invalidate()
                self.selfTestTimer = nil
                self.hud.showProcessing()
                self.transcriber.finish()
                return
            }
            let end = min(self.selfTestIndex + chunk, self.selfTestBuffer.count)
            self.transcriber.push(Array(self.selfTestBuffer[self.selfTestIndex..<end]))
            self.selfTestIndex = end
        }
    }

    /// File transcription self test: SNOOPY_SELFTEST_FILE=/path/file
    func runFileSelfTest(path: String) {
        selfTest = true
        let url = URL(fileURLWithPath: path)
        let settings = SettingsStore.shared
        let mode = PowerSource.effectiveMode(fastMode: settings.fastMode, powerSaver: settings.powerSaver)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let result = try FileTranscriber.transcribe(
                    url: url, language: settings.language, phrases: settings.phraseList,
                    replacements: settings.replacements, beam: mode.beam, smartFormatting: settings.smartFormatting
                )
                DispatchQueue.main.async {
                    self?.hud.showDone(result.text)
                    print("SNOOPY_SELFTEST_FILE: lang=\(result.language) duration=\(String(format: "%.1f", result.duration))s elapsed=\(String(format: "%.1f", result.elapsed))s")
                    print("SNOOPY_SELFTEST_FILE_TEXT: \(result.text)")
                    fflush(stdout)
                }
            } catch {
                DispatchQueue.main.async {
                    print("SNOOPY_SELFTEST_FILE_ERROR: \(error.localizedDescription)")
                    fflush(stdout)
                }
            }
        }
    }
}
