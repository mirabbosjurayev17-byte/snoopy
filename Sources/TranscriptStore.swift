import Foundation

struct HistoryEntry: Codable, Identifiable, Equatable {
    var id: UUID
    var text: String
    var rawText: String?
    var date: Date?
    var isFavorite: Bool
    var tags: [String]
    var source: String

    init(
        id: UUID = UUID(),
        text: String,
        rawText: String? = nil,
        date: Date? = Date(),
        isFavorite: Bool = false,
        tags: [String] = [],
        source: String = "dictation"
    ) {
        self.id = id
        self.text = text
        self.rawText = rawText
        self.date = date
        self.isFavorite = isFavorite
        self.tags = tags
        self.source = source
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        text = try c.decode(String.self, forKey: .text)
        rawText = try c.decodeIfPresent(String.self, forKey: .rawText)
        date = try c.decodeIfPresent(Date.self, forKey: .date)
        isFavorite = (try? c.decode(Bool.self, forKey: .isFavorite)) ?? false
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        source = (try? c.decode(String.self, forKey: .source)) ?? "dictation"
    }
}

enum ExportFormat {
    case text, json, markdown
}

/// Durable transcript storage.
/// - `history.json`: last 50 finished transcripts (newest first) with date/favorite/tags/source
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

    @Published private(set) var history: [HistoryEntry] = []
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

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func makeEncoder(pretty: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if pretty { encoder.outputFormatting = [.prettyPrinted] }
        return encoder
    }

    private func loadHistory() {
        if let data = try? Data(contentsOf: historyURL) {
            if let entries = try? Self.makeDecoder().decode([HistoryEntry].self, from: data) {
                history = entries
                return
            }
            if let legacy = try? JSONDecoder().decode([String].self, from: data) {
                history = legacy.map { HistoryEntry(text: $0, date: nil) }
                saveHistory()
                return
            }
        }
        if let legacy = UserDefaults.standard.stringArray(forKey: "history") {
            history = legacy.map { HistoryEntry(text: $0, date: nil) }
            saveHistory()
            UserDefaults.standard.removeObject(forKey: "history")
        }
    }

    private func saveHistory() {
        guard let data = try? Self.makeEncoder().encode(history) else { return }
        try? data.write(to: historyURL, options: .atomic)
    }

    @discardableResult
    func addHistory(_ text: String, rawText: String? = nil, source: String = "dictation") -> HistoryEntry? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let trimmedRaw = rawText?.trimmingCharacters(in: .whitespacesAndNewlines)
        let storedRaw = (trimmedRaw?.isEmpty == false && trimmedRaw != trimmed) ? trimmedRaw : nil
        var entry: HistoryEntry
        if let existing = history.first(where: { $0.text == trimmed }) {
            entry = existing
            entry.date = Date()
            entry.source = source
            if let storedRaw { entry.rawText = storedRaw }
            history.removeAll { $0.id == existing.id }
        } else {
            entry = HistoryEntry(text: trimmed, rawText: storedRaw, date: Date(), source: source)
        }
        history.insert(entry, at: 0)
        if history.count > 50 { history = Array(history.prefix(50)) }
        saveHistory()
        return entry
    }

    func toggleFavorite(id: UUID) {
        guard let idx = history.firstIndex(where: { $0.id == id }) else { return }
        history[idx].isFavorite.toggle()
        saveHistory()
    }

    func updateText(id: UUID, text: String) {
        guard let idx = history.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        history[idx].text = trimmed
        saveHistory()
    }

    func setTags(_ tags: [String], for id: UUID) {
        guard let idx = history.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = tags
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "#")) }
            .filter { !$0.isEmpty }
        var unique: [String] = []
        for tag in cleaned where !unique.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
            unique.append(tag)
        }
        history[idx].tags = unique
        saveHistory()
    }

    func allTags() -> [String] {
        var seen: [String] = []
        for entry in history {
            for tag in entry.tags where !seen.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                seen.append(tag)
            }
        }
        return seen.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func removeHistory(at index: Int) {
        guard history.indices.contains(index) else { return }
        history.remove(at: index)
        saveHistory()
    }

    func removeHistory(id: UUID) {
        history.removeAll { $0.id == id }
        saveHistory()
    }

    func clearHistory() {
        guard !history.isEmpty else { return }
        history.removeAll()
        saveHistory()
    }

    /// Removes non-favorite entries older than `days`. 0 = keep forever.
    func purgeOld(retentionDays: Int) {
        guard retentionDays > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86400)
        let before = history.count
        history.removeAll { entry in
            guard !entry.isFavorite, let date = entry.date else { return false }
            return date < cutoff
        }
        if history.count != before { saveHistory() }
    }

    /// Plain text (entries separated by a blank line), Markdown, or JSON.
    func exportData(format: ExportFormat) -> Data {
        switch format {
        case .json:
            return (try? Self.makeEncoder(pretty: true).encode(history)) ?? Data("[]".utf8)
        case .text:
            return Data(history.map(\.text).joined(separator: "\n\n").utf8)
        case .markdown:
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
            var out = "# Snoopy tarixi\n\n"
            for entry in history {
                let star = entry.isFavorite ? " ⭐" : ""
                let dateText = entry.date.map { formatter.string(from: $0) } ?? "—"
                out += "## \(dateText)\(star)\n\n\(entry.text)\n\n"
                if !entry.tags.isEmpty {
                    out += entry.tags.map { "`#\($0)`" }.joined(separator: " ") + "\n\n"
                }
            }
            return Data(out.utf8)
        }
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
        addHistory(text, source: "recovered")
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
