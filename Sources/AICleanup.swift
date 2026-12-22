import Foundation

/// Optional local LLM cleanup: small Qwen2.5-0.5B-Instruct (Q4_K_M, ~490 MB) run through
/// llama.cpp's `llama-completion`. Everything stays on the device. If llama-completion or the
/// model is missing, dictation works unchanged.
final class AICleanup {
    static let shared = AICleanup()
    static let modelFileName = "qwen2.5-0.5b-instruct-q4_k_m.gguf"
    static let modelURL = URL(string: "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf")!

    static var modelDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Snoopy/models", isDirectory: true)
    }

    static var modelPath: URL { modelDirectory.appendingPathComponent(modelFileName) }

    static func findLlamaCLI() -> String? {
        let candidates = ["/opt/homebrew/bin/llama-completion", "/usr/local/bin/llama-completion", "/usr/bin/llama-completion"]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) { return path }
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            for dir in envPath.split(separator: ":") {
                let candidate = "\(dir)/llama-completion"
                if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
            }
        }
        return nil
    }

    var hasLlama: Bool { Self.findLlamaCLI() != nil }
    var hasModel: Bool { FileManager.default.fileExists(atPath: Self.modelPath.path) }
    var isAvailable: Bool { hasLlama && hasModel }

    private static let systemPrompt = """
    You clean dictated text. Remove only hesitation sounds (ee, hm, uh, ээ, эм) and repeated words. Fix punctuation and capitalization. Do not translate, do not add information, do not delete meaningful or polite words. Output only the cleaned text.
    Examples:
    Input: ee salom men men bugun odov ga bordim hm ertaga ikkita uchrashuv bor
    Output: Salom, men bugun Odoo ga bordim. Ertaga ikkita uchrashuv bor.
    Input: privet kak dela segodnya my obsudim nastrojki servera
    Output: Привет, как дела? Сегодня мы обсудим настройки сервера.
    """

    // MARK: - Download model

    func downloadModel(completion: @escaping (Bool) -> Void) {
        let dir = Self.modelDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var request = URLRequest(url: Self.modelURL)
        request.timeoutInterval = 600
        request.setValue("Snoopy", forHTTPHeaderField: "User-Agent")
        URLSession.shared.downloadTask(with: request) { tmp, _, error in
            guard let tmp, error == nil else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            do {
                let dest = Self.modelPath
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: tmp, to: dest)
                SnoopyLog.info("cleanup model downloaded")
                DispatchQueue.main.async { completion(true) }
            } catch {
                DispatchQueue.main.async { completion(false) }
            }
        }.resume()
    }

    func removeModel() {
        try? FileManager.default.removeItem(at: Self.modelPath)
    }

    // MARK: - Clean

    /// Runs the local model on a background queue; completion is called on the main queue.
    func clean(_ text: String, completion: @escaping (String?) -> Void) {
        guard SettingsStore.shared.aiCleanupEnabled, isAvailable, text.count >= 4 else {
            completion(nil)
            return
        }
        guard let llama = Self.findLlamaCLI() else {
            completion(nil)
            return
        }
        let model = Self.modelPath.path
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: llama)
            let maxTokens = max(64, min(1024, text.count * 2 + 32))
            process.arguments = [
                "-m", model,
                "-sys", Self.systemPrompt,
                "-p", text,
                "-n", "\(maxTokens)",
                "--temp", "0",
                "--no-display-prompt",
                "-t", "4",
            ]
            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            do {
                try process.run()
            } catch {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            // Timeout: a 0.5B model should finish in a second or two; don't hang dictation.
            let timer = DispatchWorkItem {
                if process.isRunning { process.terminate() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: timer)
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            timer.cancel()
            _ = errData
            guard process.terminationStatus == 0 else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let raw = String(data: outData, encoding: .utf8) ?? ""
            let cleaned = Self.cleanOutput(raw)
            let accepted = Self.isSafeCleaned(original: text, cleaned: cleaned) ? cleaned : nil
            DispatchQueue.main.async { completion(accepted) }
        }
    }

    static func cleanOutput(_ raw: String) -> String {
        var lines: [String] = []
        for line in raw.split(whereSeparator: \.isNewline) {
            let s = line.trimmingCharacters(in: .whitespaces)
            if s.isEmpty || s.hasPrefix(">") || s.hasPrefix("Loading model") || s.hasPrefix("llama_") { continue }
            lines.append(s)
        }
        var s = lines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        for marker in ["<|im_end|>", "<|endoftext|>", "<|im_start|>"] {
            s = s.replacingOccurrences(of: marker, with: "")
        }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("output:") {
            s = String(s.dropFirst("output:".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if s.count >= 2, (s.hasPrefix("\"") && s.hasSuffix("\"")) || (s.hasPrefix("“") && s.hasSuffix("”")) {
            s = String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    /// Guards against small-model hallucinations: the cleaned text must keep the same rough size
    /// and share a meaningful part of the original words.
    static func isSafeCleaned(original: String, cleaned: String) -> Bool {
        guard !cleaned.isEmpty else { return false }
        let ratio = Double(cleaned.count) / Double(max(1, original.count))
        guard ratio >= 0.45, ratio <= 2.2 else { return false }
        func words(_ s: String) -> [String] {
            s.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count > 2 }
        }
        let inputWords = words(original)
        guard inputWords.count >= 3 else { return true }
        let outputWords = Set(words(cleaned))
        let overlap = inputWords.filter { outputWords.contains($0) }.count
        return Double(overlap) / Double(inputWords.count) >= 0.3
    }
}
