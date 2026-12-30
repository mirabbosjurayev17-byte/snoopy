import Darwin
import Foundation

private func snoopyMonotonicClock() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0
}

/// Thin Swift wrapper around the tinyasr + tinylid C APIs.
/// All engine calls run on one serial queue; UI callbacks are delivered on the main thread.
final class Transcriber {
    struct Word {
        let text: String
        let join: Bool
    }

    var onUpdate: ((_ stable: String, _ tail: String) -> Void)?
    var onFinish: ((_ text: String, _ rawText: String) -> Void)?
    var onError: ((String) -> Void)?
    var onLanguage: ((String) -> Void)?

    private let queue = DispatchQueue(label: "com.abbos.snoopy.engine", qos: .userInteractive)
    private var models: OpaquePointer?
    private var session: OpaquePointer?
    private var lidModel: OpaquePointer?
    private var lidLangCount = 0
    private var lidUz = -1
    private var lidRu = -1
    private var lidEn = -1

    private var committed: [Word] = []
    private var open: [Word] = []
    private var tail: [Word] = []
    private var sessionActive = false
    private var rules: [ReplacementRule] = []
    private var beam: UInt32 = 4
    private var smartFormatting = true
    private var lastStable: String?
    private var lastTail: String?

    // Auto language detection (tinylid)
    private var autoMode = false
    private var currentLang = "uz-Latin-Russian"
    private var autoBuffer: [Float] = []
    private var samplesSinceDetect = 0
    private var candidateLang: String?
    private var candidateCount = 0
    private var pendingLang: String?
    private var commitSincePush = false
    private let autoWindow = 80000          // last 5 s of audio
    private let autoDetectInterval = 16000  // run tinylid every 1.0 s of new audio
    private let autoMinSpeech = 14400       // need >= 0.9 s of speech

    private var threads: UInt32 = 4

    // MARK: - Model loading

    /// Real path of the running executable (resolves symlinks like /opt/homebrew/bin/snoopy).
    static func resolvedExecutableURL() -> URL {
        var size: UInt32 = 4096
        var buffer = [CChar](repeating: 0, count: Int(size))
        if _NSGetExecutablePath(&buffer, &size) == 0 {
            if let resolved = realpath(buffer, nil) {
                let url = URL(fileURLWithPath: String(cString: resolved))
                free(resolved)
                return url
            }
            return URL(fileURLWithPath: String(cString: buffer))
        }
        return URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    }

    static func modelsDirectory() -> URL? {
        let fm = FileManager.default
        if let res = Bundle.main.resourceURL?.appendingPathComponent("models"),
           fm.fileExists(atPath: res.appendingPathComponent("uz.tzf").path) {
            return res
        }
        // CLI invoked through a symlink (e.g. /opt/homebrew/bin/snoopy): resolve to the .app bundle.
        let exe = resolvedExecutableURL()
        let appRes = exe.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/models")
        if fm.fileExists(atPath: appRes.appendingPathComponent("uz.tzf").path) { return appRes }
        // Development fallback: run from the project root.
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/models")
        if fm.fileExists(atPath: cwd.appendingPathComponent("uz.tzf").path) { return cwd }
        return nil
    }

    /// Loads the models in the background so the first dictation is instant.
    func prepare() {
        queue.async { [weak self] in
            _ = self?.loadModelsIfNeeded()
        }
    }

    private func loadModelsIfNeeded() -> Bool {
        if models != nil { return true }
        guard let dir = Transcriber.modelsDirectory() else {
            deliverError("Modellar topilmadi (Resources/models). `scripts/fetch_models.sh` ni ishga tushiring.")
            return false
        }
        do {
            let asr = try Data(contentsOf: dir.appendingPathComponent("uz.tzf"))
            let vad = try Data(contentsOf: dir.appendingPathComponent("silero_vad.onnx"))
            var err = [CChar](repeating: 0, count: 256)
            let m: OpaquePointer? = asr.withUnsafeBytes { asrPtr in
                vad.withUnsafeBytes { vadPtr in
                    tinyasr_load(
                        asrPtr.bindMemory(to: UInt8.self).baseAddress, asr.count,
                        vadPtr.bindMemory(to: UInt8.self).baseAddress, vad.count,
                        &err, err.count
                    )
                }
            }
            guard let m else {
                deliverError("Model yuklanmadi: \(String(cString: err))")
                return false
            }
            if let para = try? Data(contentsOf: dir.appendingPathComponent("tinypar.tpar")), !para.isEmpty {
                _ = para.withUnsafeBytes { ptr in
                    tinyasr_set_para(m, ptr.bindMemory(to: UInt8.self).baseAddress, para.count, &err, err.count)
                }
            }
            threads = PowerSource.recommendedThreads()
            tinyasr_set_threads(m, threads)
            models = m
            loadLidIfAvailable(dir: dir, vad: vad)
            return true
        } catch {
            deliverError("Model fayllarini oʻqib boʻlmadi: \(error.localizedDescription)")
            return false
        }
    }

    private func loadLidIfAvailable(dir: URL, vad: Data) {
        guard lidModel == nil,
              let lidData = try? Data(contentsOf: dir.appendingPathComponent("tinylid.bin")),
              !lidData.isEmpty else { return }
        let lid: OpaquePointer? = lidData.withUnsafeBytes { ptr in
            tinylid_load(ptr.bindMemory(to: UInt8.self).baseAddress, lidData.count)
        }
        guard let lid else { return }
        _ = vad.withUnsafeBytes { ptr in
            tinylid_set_vad(lid, ptr.bindMemory(to: UInt8.self).baseAddress, vad.count)
        }
        tinylid_set_threads(lid, 2)
        lidModel = lid
        lidLangCount = Int(tinylid_num_languages(lid))
        for i in 0..<lidLangCount {
            guard let p = tinylid_language(lid, UInt32(i)) else { continue }
            switch String(cString: p) {
            case "uz": lidUz = i
            case "ru": lidRu = i
            case "en": lidEn = i
            default: break
            }
        }
    }

    // MARK: - Session

    func startSession(
        language: String,
        replacements: String,
        beam: UInt32,
        smartFormatting: Bool = true,
        threads: UInt32 = PowerSource.recommendedThreads()
    ) {
        queue.async { [weak self] in
            guard let self, self.loadModelsIfNeeded(), let models = self.models else { return }
            tinyasr_set_threads(models, threads)
            self.freeSessionLocked()
            self.committed = []
            self.open = []
            self.tail = []
            self.lastStable = nil
            self.lastTail = nil
            self.rules = DictionaryRules.parse(replacements)
            self.beam = beam == 0 ? 4 : beam
            self.smartFormatting = smartFormatting
            self.autoMode = (language == LanguageMode.auto.rawValue)
            self.resetAutoLocked()
            self.currentLang = self.autoMode ? "uz-Latin-Russian" : language
            self.createSessionLocked(lang: self.currentLang)
            self.deliverLanguage(self.currentLang)
            _ = models
        }
    }

    private func createSessionLocked(lang: String) {
        guard let models else { return }
        guard let s = tinyasr_session_new(models, lang, lang, snoopyMonotonicClock, beam, 0) else {
            deliverError("Sessiya boshlanmadi")
            return
        }
        session = s
        sessionActive = true
    }

    func push(_ pcm: [Float]) {
        guard !pcm.isEmpty else { return }
        queue.async { [weak self] in
            guard let self, let s = self.session, self.sessionActive else { return }
            let json: UnsafePointer<CChar>? = pcm.withUnsafeBufferPointer { ptr in
                tinyasr_session_push(s, ptr.baseAddress, ptr.count)
            }
            self.handleEventsLocked(json, finished: false)
            if self.autoMode {
                // Switch language only at a finished sentence, so a sentence is never split between models.
                if self.commitSincePush {
                    self.commitSincePush = false
                    if let target = self.pendingLang, target != self.currentLang {
                        self.pendingLang = nil
                        self.switchLanguageLocked(to: target)
                    }
                }
                if self.session != nil { self.autoDetectLocked(pcm) }
            }
        }
    }

    func finish() {
        queue.async { [weak self] in
            guard let self, let s = self.session, self.sessionActive else { return }
            let json = tinyasr_session_finish(s)
            self.handleEventsLocked(json, finished: true)
            let normalizedFinal = self.joined(self.committed)
            let normalizedFallback = self.joined(self.committed + self.open + self.tail)
            let rawFinal = self.joined(self.committed, normalize: false)
            let rawFallback = self.joined(self.committed + self.open + self.tail, normalize: false)
            let final = SmartText.processFinal(normalizedFinal, rules: self.rules, enabled: self.smartFormatting)
            let fallback = SmartText.processFinal(normalizedFallback, rules: self.rules, enabled: self.smartFormatting)
            self.freeSessionLocked()
            self.resetAutoLocked()
            let text = final.isEmpty ? fallback : final
            let rawText = rawFinal.isEmpty ? rawFallback : rawFinal
            DispatchQueue.main.async { self.onFinish?(text, rawText) }
        }
    }

    func cancel() {
        queue.async { [weak self] in
            guard let self else { return }
            self.freeSessionLocked()
            self.committed = []
            self.open = []
            self.tail = []
            self.lastStable = nil
            self.lastTail = nil
            self.resetAutoLocked()
        }
    }

    private func freeSessionLocked() {
        if let s = session { tinyasr_session_free(s) }
        session = nil
        sessionActive = false
    }

    private func resetAutoLocked() {
        autoBuffer = []
        samplesSinceDetect = 0
        candidateLang = nil
        candidateCount = 0
        pendingLang = nil
        commitSincePush = false
    }

    // MARK: - Auto language detection (tinylid)

    private func autoDetectLocked(_ pcm: [Float]) {
        autoBuffer.append(contentsOf: pcm)
        if autoBuffer.count > autoWindow {
            autoBuffer.removeFirst(autoBuffer.count - autoWindow)
        }
        samplesSinceDetect += pcm.count
        guard samplesSinceDetect >= autoDetectInterval else { return }
        samplesSinceDetect = 0
        guard let lid = lidModel, lidUz >= 0, lidRu >= 0, lidEn >= 0 else { return }
        let n = autoBuffer.count
        guard n >= autoMinSpeech else { return }

        var speech = [Float](repeating: 0, count: n)
        let speechCount: Int = autoBuffer.withUnsafeBufferPointer { src in
            speech.withUnsafeMutableBufferPointer { dst in
                Int(tinylid_speech(lid, src.baseAddress, n, dst.baseAddress))
            }
        }
        guard speechCount >= autoMinSpeech else { return }

        var probs = [Float](repeating: 0, count: lidLangCount)
        let rc: Int32 = speech.withUnsafeBufferPointer { sp in
            probs.withUnsafeMutableBufferPointer { pp in
                tinylid_predict(lid, sp.baseAddress, speechCount, 16000, 0, pp.baseAddress)
            }
        }
        guard rc == 0 else { return }

        let total = probs[lidUz] + probs[lidRu] + probs[lidEn]
        guard total > 0.25 else { return }
        let pUzRu = (probs[lidUz] + probs[lidRu]) / total
        let pEn = probs[lidEn] / total

        let target: String
        if pEn >= 0.72 && pEn > pUzRu {
            target = "en"
        } else if pUzRu >= 0.72 && pUzRu > pEn {
            target = "uz-Latin-Russian"
        } else {
            return
        }
        if target == currentLang {
            candidateLang = nil
            candidateCount = 0
            pendingLang = nil
            return
        }
        if target == candidateLang {
            candidateCount += 1
        } else {
            candidateLang = target
            candidateCount = 1
        }
        if candidateCount >= 2 {
            pendingLang = target
        }
    }

    private func switchLanguageLocked(to target: String) {
        guard let s = session else { return }
        let json = tinyasr_session_finish(s)
        handleEventsLocked(json, finished: false)
        tinyasr_session_free(s)
        session = nil
        sessionActive = false
        currentLang = target
        candidateLang = nil
        candidateCount = 0
        pendingLang = nil
        commitSincePush = false
        autoBuffer = []
        samplesSinceDetect = 0
        createSessionLocked(lang: target)
        deliverLanguage(target)
    }

    // MARK: - Events

    private func handleEventsLocked(_ json: UnsafePointer<CChar>?, finished: Bool) {
        guard let json else { return }
        let str = String(cString: json)
        guard let data = str.data(using: .utf8),
              let events = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }

        let debugEvents = ProcessInfo.processInfo.environment["SNOOPY_DEBUG_EVENTS"] == "1"
        for event in events {
            guard let type = event["type"] as? String else { continue }
            if debugEvents && (finished || type != "partial") {
                var count = 0
                if let w = event["words"] as? [Any] { count = w.count }
                if let o = event["open"] as? [Any] { count += o.count }
                if let t = event["tail"] as? [Any] { count += t.count }
                print("SNOOPY_EVENT finished=\(finished) type=\(type) words=\(count)")
                fflush(stdout)
            }
            switch type {
            case "commit":
                committed.append(contentsOf: parseWords(event["words"]))
                open = []
                tail = []
                commitSincePush = true
            case "replace":
                committed = parseWords(event["words"])
                open = []
                tail = []
            case "partial":
                open = parseWords(event["open"])
                tail = parseWords(event["tail"])
            case "language":
                if let lang = event["lang"] as? String, lang != currentLang {
                    currentLang = lang
                    deliverLanguage(lang)
                }
            default:
                break
            }
        }

        let stable = DictionaryRules.apply(rules, to: joined(committed + open))
        let tailText = DictionaryRules.apply(rules, to: joined(tail, leadingSpace: !stable.isEmpty && !tail.isEmpty))
        if stable != lastStable || tailText != lastTail {
            lastStable = stable
            lastTail = tailText
            DispatchQueue.main.async { [weak self] in self?.onUpdate?(stable, tailText) }
        }
    }

    private func parseWords(_ value: Any?) -> [Word] {
        guard let arr = value as? [[String: Any]] else { return [] }
        return arr.compactMap { w in
            guard let text = w["text"] as? String else { return nil }
            return Word(text: text, join: w["join"] as? Bool ?? false)
        }
    }

    private func joined(_ words: [Word], leadingSpace: Bool = false, normalize: Bool = true) -> String {
        var out = ""
        var first = !leadingSpace
        for w in words {
            let isNewline = w.text == "\n" || w.text == "\n\n"
            let text = isNewline ? w.text : (normalize ? TextNormalizer.normalize(w.text) : w.text)
            if first {
                first = false
            } else if !w.join && !text.hasPrefix("\n") && !out.hasSuffix("\n") {
                out += " "
            }
            out += text
        }
        return out
    }

    private func deliverLanguage(_ lang: String) {
        DispatchQueue.main.async { [weak self] in self?.onLanguage?(lang) }
    }

    private func deliverError(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.onError?(message)
        }
    }
}
