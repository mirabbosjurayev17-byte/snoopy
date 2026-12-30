import Foundation

var failures = 0
var checks = 0

func check(_ condition: Bool, _ message: String) {
    checks += 1
    if !condition {
        failures += 1
        print("FAIL: \(message)")
    }
}

// MARK: - TextNormalizer

print("== TextNormalizer")
let raw = "şepalatingizdan Qopağon yölning körganda öçdi Şu Özing"
let expected = "shepalatingizdan Qopag\u{02BB}on yo\u{02BB}lning ko\u{02BB}rganda o\u{02BB}chdi Shu O\u{02BB}zing"
check(TextNormalizer.normalize(raw) == expected, "diacritics mapping: got \(TextNormalizer.normalize(raw))")
check(TextNormalizer.normalize("Xuddi qulga öxşab indamay böşab ketyapman.") == "Xuddi qulga o\u{02BB}xshab indamay bo\u{02BB}shab ketyapman.", "lowercase ö/ş")
check(TextNormalizer.normalize("Привет! Как дела?") == "Привет! Как дела?", "Russian untouched")
check(TextNormalizer.normalize("Please open the settings window.") == "Please open the settings window.", "English untouched")
check(TextNormalizer.normalize("") == "", "empty string")

// MARK: - DictionaryRules

print("== DictionaryRules")
let rules = DictionaryRules.parse("odov = Odoo\nsnupi = Snoopy\n# comment\n\nbroken\nfoo→Bar")
check(rules.count == 3, "parse count expected 3, got \(rules.count)")
check(DictionaryRules.apply(rules, to: "Odov nima? snupi yaxshi, odovlar emas.") == "Odoo nima? Snoopy yaxshi, odovlar emas.", "whole-word, case-insensitive, punctuation")
check(DictionaryRules.apply(rules, to: "SNUPI, odov!") == "Snoopy, Odoo!", "uppercase + punctuation")
check(DictionaryRules.apply(rules, to: "foo bar") == "Bar bar", "arrow separator")
let multi = DictionaryRules.parse("odov ga = Odoo'ga")
check(DictionaryRules.apply(multi, to: "odov ga kirdi") == "Odoo'ga kirdi", "multi-word replacement")
let dollar = DictionaryRules.parse("narx = $5")
check(DictionaryRules.apply(dollar, to: "narx") == "$5", "dollar sign in replacement")
let cyr = DictionaryRules.parse("снупи = Snoopy")
check(DictionaryRules.apply(cyr, to: "снупи идёт") == "Snoopy идёт", "Cyrillic rule")
check(TextNormalizer.normalize("Qopağon", rules: rules) == "Qopag\u{02BB}on", "normalizer + rules combined")

// MARK: - SmartText

print("== SmartText")
check(SmartText.normalizeNumbers("ikki yuz ellik ming") == "250 000", "uz 250000, got \(SmartText.normalizeNumbers("ikki yuz ellik ming"))")
check(SmartText.normalizeNumbers("yigirma besh") == "25", "uz 25")
check(SmartText.normalizeNumbers("bir narsa") == "bir narsa", "single bir untouched")
check(SmartText.normalizeNumbers("yuz") == "100", "single yuz → 100")
check(SmartText.normalizeNumbers("uch million ikki yuz ming") == "3 200 000", "uz 3.2M, got \(SmartText.normalizeNumbers("uch million ikki yuz ming"))")
check(SmartText.normalizeNumbers("двести пятьдесят тысяч") == "250 000", "ru 250000, got \(SmartText.normalizeNumbers("двести пятьдесят тысяч"))")
check(SmartText.normalizeNumbers("сто двадцать три") == "123", "ru 123")
check(SmartText.normalizeNumbers("пять") == "пять", "single ru five untouched")
check(SmartText.normalizeNumbers("narxi ikki yuz ellik ming so'm.") == "narxi 250 000 so'm.", "number in sentence")

check(SmartText.applyVoiceCommands("salom vergul dunyo nuqta") == "Salom, dunyo.", "comma/period commands, got \(SmartText.applyVoiceCommands("salom vergul dunyo nuqta"))")
check(SmartText.applyVoiceCommands("birinchi qator yangi qator ikkinchi qator") == "Birinchi qator\nIkkinchi qator", "new line command")
check(SmartText.applyVoiceCommands("bir yangi paragraf ikki") == "Bir\n\nIkki", "new paragraph command")
check(SmartText.applyVoiceCommands("bu savol so'roq belgisi") == "Bu savol?", "question mark command")
check(SmartText.applyVoiceCommands("men bugun bordim o'chir") == "Men bugun", "delete last word, got \(SmartText.applyVoiceCommands("men bugun bordim o'chir"))")
check(SmartText.applyVoiceCommands("birinchi gap. ikkinchi gap. scratch that") == "Birinchi gap.", "scratch that sentence, got \(SmartText.applyVoiceCommands("birinchi gap. ikkinchi gap. scratch that"))")
check(SmartText.processFinal("men men bugun keldim") == "Men bugun keldim", "repeated word collapse")
check(SmartText.processFinal("ee salom hm dunyo") == "Salom dunyo", "fillers removed, got \(SmartText.processFinal("ee salom hm dunyo"))")
check(SmartText.cleanupSpacing("github.com saytiga kiring") == "Github.com saytiga kiring", "domain dot not split, got \(SmartText.cleanupSpacing("github.com saytiga kiring"))")
check(SmartText.cleanupSpacing("narx 1,5 ming") == "Narx 1,5 ming", "decimal comma not split, got \(SmartText.cleanupSpacing("narx 1,5 ming"))")
check(SmartText.processFinal("odov ga ikki yuz ming so'm vergul mayli", rules: rules) == "Odoo ga 200 000 so'm, mayli", "pipeline, got \(SmartText.processFinal("odov ga ikki yuz ming so'm vergul mayli", rules: rules))")

// MARK: - PowerSource / accuracy guardrails

print("== PowerSource")
let saverMode = PowerSource.effectiveMode(fastMode: false, powerSaver: true)
check(saverMode.beam == 4, "battery saver must keep beam 4, got \(saverMode.beam)")
check(saverMode.lowCPU == false, "battery saver must not enable low_cpu")
check(PowerSource.effectiveMode(fastMode: true, powerSaver: true).beam == 1, "explicit fast mode is beam 1")
check(PowerSource.recommendedThreads(powerSaver: true, onBattery: true) <= 2, "battery saver reduces threads only")
check(PowerSource.recommendedThreads(powerSaver: false, onBattery: true) >= 2, "normal battery mode keeps accuracy threads")

// MARK: - ReleaseInfo

print("== ReleaseInfo")
let releaseJSON = """
{"tag_name":"v0.2.0","html_url":"https://github.com/x/y/releases/tag/v0.2.0","body":"notes","assets":[{"name":"Snoopy.zip","browser_download_url":"https://example.com/Snoopy.zip"},{"name":"Snoopy.zip.sha256","browser_download_url":"https://example.com/Snoopy.zip.sha256"}]}
"""
let parsed = ReleaseInfo.parse(Data(releaseJSON.utf8))
check(parsed?.version == "0.2.0", "parse version")
check(parsed?.zipURL.absoluteString == "https://example.com/Snoopy.zip", "parse zip asset")
check(parsed?.notes == "notes", "parse notes")
check(ReleaseInfo.parse(Data("not json".utf8)) == nil, "invalid json")
let listJSON = """
[{"tag_name":"v0.3.0-beta.1","draft":false,"html_url":"https://github.com/x/y/releases/tag/v0.3.0-beta.1","body":"beta","assets":[{"name":"Snoopy.zip","browser_download_url":"https://example.com/Snoopy.zip"}]},
 {"tag_name":"v0.2.1","draft":false,"html_url":"https://github.com/x/y/releases/tag/v0.2.1","body":"stable","assets":[{"name":"Snoopy.zip","browser_download_url":"https://example.com/Snoopy.zip"}]}]
"""
check(ReleaseInfo.parseList(Data(listJSON.utf8))?.version == "0.3.0-beta.1", "beta list picks first prerelease")
check(ReleaseInfo.isVersion("0.2.0", newerThan: "0.1.9"), "0.2.0 > 0.1.9")
check(!ReleaseInfo.isVersion("0.1.0", newerThan: "0.1.0"), "0.1.0 == 0.1.0")
check(ReleaseInfo.isVersion("0.10.0", newerThan: "0.9.9"), "0.10.0 > 0.9.9")
check(ReleaseInfo.isVersion("1.0.0", newerThan: "0.99.99"), "1.0.0 > 0.99.99")
check(!ReleaseInfo.isVersion("0.1.0", newerThan: "0.1.1"), "0.1.0 < 0.1.1")
check(ReleaseInfo.isVersion("0.2", newerThan: "0.1.9"), "0.2 > 0.1.9")
check(ReleaseInfo.isVersion("0.3.0", newerThan: "0.3.0-beta.1"), "release > its prerelease")
check(!ReleaseInfo.isVersion("0.3.0-beta.1", newerThan: "0.3.0"), "prerelease < release")
check(ReleaseInfo.isVersion("0.3.0-beta.2", newerThan: "0.3.0-beta.1"), "beta.2 > beta.1")
check(ReleaseInfo.isVersion("0.3.0-beta.1", newerThan: "0.2.1"), "0.3.0-beta.1 > 0.2.1")

// MARK: - TranscriptStore

print("== TranscriptStore")
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("snoopy-tests-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: tmp) }

let s1 = TranscriptStore(directory: tmp)
check(s1.history.isEmpty && s1.recoveredText == nil, "fresh store is empty")
let e1 = s1.addHistory("first")
check(e1?.text == "first" && e1?.date != nil && e1?.source == "dictation", "addHistory returns entry with date/source")
let rawEntry = s1.addHistory("Yakuniy matn", rawText: "Xom natija", source: "dictation")
check(rawEntry?.rawText == "Xom natija", "raw transcript is stored separately")
if let rawID = rawEntry?.id {
    s1.updateText(id: rawID, text: "Tahrirlangan matn")
    check(s1.history.first(where: { $0.id == rawID })?.text == "Tahrirlangan matn", "history text can be edited")
    s1.removeHistory(id: rawID)
}
s1.addHistory("second")
s1.addHistory("first")
check(s1.history.map(\.text) == ["first", "second"], "dedupe + newest first, got \(s1.history.map(\.text))")
check(s1.history.first?.source == "dictation", "dedupe keeps entry")

if let id = s1.history.first?.id {
    s1.toggleFavorite(id: id)
    check(s1.history.first?.isFavorite == true, "toggle favorite on")
    s1.setTags(["ish", "#muhim", " ish "], for: id)
    check(s1.history.first?.tags == ["ish", "muhim"], "tags normalized + deduped, got \(s1.history.first?.tags ?? [])")
    check(s1.allTags() == ["ish", "muhim"], "allTags sorted")
}

s1.journal("live partial text")
s1.flush()
check(FileManager.default.fileExists(atPath: tmp.appendingPathComponent("current.txt").path), "journal file written")

let s2 = TranscriptStore(directory: tmp)
check(s2.recoveredText == "live partial text", "journal recovered, got \(String(describing: s2.recoveredText))")
check(s2.history.first?.text == "live partial text" && s2.history.first?.source == "recovered", "recovered text prepended to history")
check(!FileManager.default.fileExists(atPath: tmp.appendingPathComponent("current.txt").path), "journal removed after recovery")
check(s2.history.first(where: { $0.text == "first" })?.isFavorite == true, "favorite persisted across reload")

for i in 0..<60 { s2.addHistory("item \(i)") }
check(s2.history.count == 50, "history capped at 50, got \(s2.history.count)")
check(s2.history.first?.text == "item 59", "newest entry first after cap")

if let firstID = s2.history.first?.id {
    s2.removeHistory(id: firstID)
    check(s2.history.first?.text == "item 58", "remove by id")
}
s2.removeHistory(at: 0)
check(s2.history.first?.text == "item 57", "remove at index")

let textExport = String(data: s2.exportData(format: .text), encoding: .utf8) ?? ""
check(textExport.contains("item 56") && textExport.contains("\n\n"), "text export")
let mdExport = String(data: s2.exportData(format: .markdown), encoding: .utf8) ?? ""
check(mdExport.hasPrefix("# Snoopy tarixi") && mdExport.contains("## "), "markdown export")
let jsonExport = s2.exportData(format: .json)
let jd = JSONDecoder(); jd.dateDecodingStrategy = .iso8601
let decoded = try? jd.decode([HistoryEntry].self, from: jsonExport)
check(decoded?.count == s2.history.count, "json export")

s2.clearHistory()
check(s2.history.isEmpty, "clear history")
let s3 = TranscriptStore(directory: tmp)
check(s3.history.isEmpty, "clear persisted")
s3.journal("a")
s3.journal("b")
s3.flush()
let s4 = TranscriptStore(directory: tmp)
check(s4.recoveredText == "b", "throttled journal flush keeps latest, got \(String(describing: s4.recoveredText))")

// Retention: old non-favorites removed, favorites kept
let retentionDir = FileManager.default.temporaryDirectory.appendingPathComponent("snoopy-retention-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: retentionDir) }
try? FileManager.default.createDirectory(at: retentionDir, withIntermediateDirectories: true)
let old = Date().addingTimeInterval(-40 * 86400)
let recent = Date().addingTimeInterval(-2 * 86400)
let seed = [
    HistoryEntry(text: "old", date: old, isFavorite: false),
    HistoryEntry(text: "old fav", date: old, isFavorite: true),
    HistoryEntry(text: "new", date: recent, isFavorite: false),
]
let enc = JSONEncoder()
enc.dateEncodingStrategy = .iso8601
try? enc.encode(seed).write(to: retentionDir.appendingPathComponent("history.json"))
let rs = TranscriptStore(directory: retentionDir)
rs.purgeOld(retentionDays: 30)
check(rs.history.map(\.text) == ["old fav", "new"], "purge keeps favorites and recent, got \(rs.history.map(\.text))")

print(failures == 0 ? "ALL LOGIC TESTS PASSED (\(checks) checks)" : "\(failures) FAILURES / \(checks) checks")
exit(failures == 0 ? 0 : 1)
