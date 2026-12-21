import Foundation

/// Durable transcript storage.
/// - `history.json`: last 50 finished transcripts (newest first)
/// - `current.txt`: live snapshot of the session in progress (written at most ~3x per second)
/// If the app crashes, the microphone dies or recording is interrupted, `current.txt` is recovered into history on next launch.
final class TranscriptStore: ObservableObject {
    static let shared = TranscriptStore()

    private let fm = FileManager.default
    private let dir: URL
    private let historyURL: URL
    private let currentURL: URL
    private let ioQueue = DispatchQueue(label: "com.abbos.snoopy.store", qos: .utility)

    private var lastJournalWrite = Date.distantPast
    private var pendingJournal: String?
    private var pendingWork: DispatchWorkItem?

    @Published private(set) var history: [String] = []
    private(set) var recoveredText: String?

    convenience init() {
        if let override = ProcessInfo.processInfo.environment["SNOOPY_SUPPORT_DIR"], !override.isEmpty {
            self.init(directory: URL(fileURLWithPath: override, isDirectory: true))
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.init(directory: base.appendingPathComponent("Snoopy", isDirectory: true))
        }
    }

    init(directory: URL) {
        dir = directory
        historyURL = dir.appendingPathComponent("history.json")
        currentURL = dir.appendingPathComponent("current.txt")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        loadHistory()
        recoverJournal()
    }

    // MARK: - History

    private func loadHistory() {
        if let data = try? Data(contentsOf: historyURL),
           let arr = try? JSONDecoder().decode([String].self, from: data) {
            history = arr
        } else if let legacy = UserDefaults.standard.stringArray(forKey: "history") {
            history = legacy
            saveHistory()
            UserDefaults.standard.removeObject(forKey: "history")
        }
    }

    private func saveHistory() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        try? data.write(to: historyURL, options: .atomic)
    }

    func addHistory(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        history.removeAll { $0 == trimmed }
        history.insert(trimmed, at: 0)
        if history.count > 50 { history = Array(history.prefix(50)) }
        saveHistory()
    }

    func removeHistory(at index: Int) {
        guard history.indices.contains(index) else { return }
        history.remove(at: index)
        saveHistory()
    }

    func removeHistory(_ text: String) {
        history.removeAll { $0 == text }
        saveHistory()
    }

    func clearHistory() {
        guard !history.isEmpty else { return }
        history.removeAll()
        saveHistory()
    }

    /// Plain text (entries separated by a blank line) or JSON when the file extension is `.json`.
    func exportData(json: Bool) -> Data {
        if json {
            return (try? JSONEncoder().encode(history)) ?? Data("[]".utf8)
        }
        return Data(history.joined(separator: "\n\n").utf8)
    }

    // MARK: - Journal

    private func recoverJournal() {
        guard let data = try? Data(contentsOf: currentURL),
              let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            try? fm.removeItem(at: currentURL)
            return
        }
        recoveredText = text
        addHistory(text)
        try? fm.removeItem(at: currentURL)
    }

    /// Throttled snapshot of the live session text (safe to call on every partial update).
    func journal(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let now = Date()
        let elapsed = now.timeIntervalSince(lastJournalWrite)
        if elapsed >= 0.35 {
            pendingWork?.cancel()
            pendingWork = nil
            pendingJournal = nil
            lastJournalWrite = now
            writeJournal(trimmed)
            return
        }
        pendingJournal = trimmed
        guard pendingWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingWork = nil
            if let pending = self.pendingJournal {
                self.pendingJournal = nil
                self.lastJournalWrite = Date()
                self.writeJournal(pending)
            }
        }
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (0.35 - elapsed), execute: work)
    }

    private func writeJournal(_ text: String) {
        let url = currentURL
        ioQueue.async {
            try? Data(text.utf8).write(to: url, options: .atomic)
        }
    }

    func clearJournal() {
        pendingWork?.cancel()
        pendingWork = nil
        pendingJournal = nil
        lastJournalWrite = .distantPast
        let url = currentURL
        ioQueue.async { try? FileManager.default.removeItem(at: url) }
    }

    /// Writes any pending journal snapshot before the app terminates.
    func flush() {
        pendingWork?.cancel()
        pendingWork = nil
        if let pending = pendingJournal {
            pendingJournal = nil
            writeJournal(pending)
        }
        ioQueue.sync {}
    }
}
