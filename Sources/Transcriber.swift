import Foundation

private func snoopyMonotonicClock() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0
}

/// Thin Swift wrapper around the tinyasr C API.
/// All engine calls run on one serial queue; UI callbacks are delivered on the main thread.
final class Transcriber {
    struct Word {
        let text: String
        let join: Bool
    }

    var onUpdate: ((_ stable: String, _ tail: String) -> Void)?
    var onFinish: ((String) -> Void)?
    var onError: ((String) -> Void)?

    private let queue = DispatchQueue(label: "com.abbos.snoopy.engine", qos: .userInteractive)
    private var models: OpaquePointer?
    private var session: OpaquePointer?
    private var committed: [Word] = []
    private var open: [Word] = []
    private var tail: [Word] = []
    private var sessionActive = false
    private let threads: UInt32 = 4

    // MARK: - Model loading

    static func modelsDirectory() -> URL? {
        let fm = FileManager.default
        if let res = Bundle.main.resourceURL?.appendingPathComponent("models"),
           fm.fileExists(atPath: res.appendingPathComponent("uz.tzf").path) {
            return res
        }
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
            if let paraURL = Optional(dir.appendingPathComponent("tinypar.tpar")),
               let para = try? Data(contentsOf: paraURL), !para.isEmpty {
                _ = para.withUnsafeBytes { ptr in
                    tinyasr_set_para(m, ptr.bindMemory(to: UInt8.self).baseAddress, para.count, &err, err.count)
                }
            }
            tinyasr_set_threads(m, threads)
            models = m
            return true
        } catch {
            deliverError("Model fayllarini oʻqib boʻlmadi: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Session

    func startSession(language: String, phrases: [String]) {
        queue.async { [weak self] in
            guard let self, self.loadModelsIfNeeded(), let models = self.models else { return }
            self.freeSessionLocked()
            self.committed = []
            self.open = []
            self.tail = []
            guard let s = tinyasr_session_new(models, language, nil, snoopyMonotonicClock, 4, 0) else {
                self.deliverError("Sessiya boshlanmadi")
                return
            }
            if !phrases.isEmpty {
                let title = phrases.joined(separator: ", ")
                title.withCString { ptr in
                    tinyasr_session_set_context(s, ptr, nil, nil, 0)
                }
            }
            self.session = s
            self.sessionActive = true
        }
    }

    func push(_ pcm: [Float]) {
        guard !pcm.isEmpty else { return }
        queue.async { [weak self] in
            guard let self, let s = self.session, self.sessionActive else { return }
            let json: UnsafePointer<CChar>? = pcm.withUnsafeBufferPointer { ptr in
                tinyasr_session_push(s, ptr.baseAddress, ptr.count)
            }
            self.handleEvents(json, finished: false)
        }
    }

    func finish() {
        queue.async { [weak self] in
            guard let self, let s = self.session, self.sessionActive else { return }
            let json = tinyasr_session_finish(s)
            self.handleEvents(json, finished: true)
            let final = self.joined(self.committed).trimmingCharacters(in: .whitespacesAndNewlines)
            let fallback = self.joined(self.committed + self.open + self.tail).trimmingCharacters(in: .whitespacesAndNewlines)
            self.freeSessionLocked()
            let text = final.isEmpty ? fallback : final
            DispatchQueue.main.async { self.onFinish?(text) }
        }
    }

    func cancel() {
        queue.async { [weak self] in
            guard let self else { return }
            self.freeSessionLocked()
            self.committed = []
            self.open = []
            self.tail = []
        }
    }

    private func freeSessionLocked() {
        if let s = session { tinyasr_session_free(s) }
        session = nil
        sessionActive = false
    }

    // MARK: - Events

    private func handleEvents(_ json: UnsafePointer<CChar>?, finished: Bool) {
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
            case "replace":
                committed = parseWords(event["words"])
                open = []
                tail = []
            case "partial":
                open = parseWords(event["open"])
                tail = parseWords(event["tail"])
            default:
                break
            }
        }

        let stable = joined(committed + open)
        let tailText = joined(tail, leadingSpace: !stable.isEmpty && !tail.isEmpty)
        DispatchQueue.main.async { self.onUpdate?(stable, tailText) }
    }

    private func parseWords(_ value: Any?) -> [Word] {
        guard let arr = value as? [[String: Any]] else { return [] }
        return arr.compactMap { w in
            guard let text = w["text"] as? String else { return nil }
            return Word(text: text, join: w["join"] as? Bool ?? false)
        }
    }

    private func joined(_ words: [Word], leadingSpace: Bool = false) -> String {
        var out = ""
        var first = !leadingSpace
        for w in words {
            let isNewline = w.text == "\n" || w.text == "\n\n"
            let text = isNewline ? w.text : TextNormalizer.normalize(w.text)
            if first {
                first = false
            } else if !w.join && !text.hasPrefix("\n") && !out.hasSuffix("\n") {
                out += " "
            }
            out += text
        }
        return out
    }

    private func deliverError(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.onError?(message)
        }
    }
}
