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
check(ReleaseInfo.isVersion("0.2.0", newerThan: "0.1.9"), "0.2.0 > 0.1.9")
check(!ReleaseInfo.isVersion("0.1.0", newerThan: "0.1.0"), "0.1.0 == 0.1.0")
check(ReleaseInfo.isVersion("0.10.0", newerThan: "0.9.9"), "0.10.0 > 0.9.9")
check(ReleaseInfo.isVersion("1.0.0", newerThan: "0.99.99"), "1.0.0 > 0.99.99")
check(!ReleaseInfo.isVersion("0.1.0", newerThan: "0.1.1"), "0.1.0 < 0.1.1")
check(ReleaseInfo.isVersion("0.2", newerThan: "0.1.9"), "0.2 > 0.1.9")

// MARK: - TranscriptStore

print("== TranscriptStore")
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("snoopy-tests-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: tmp) }

let s1 = TranscriptStore(directory: tmp)
check(s1.history.isEmpty && s1.recoveredText == nil, "fresh store is empty")
s1.addHistory("first")
s1.addHistory("second")
s1.addHistory("first")
check(s1.history == ["first", "second"], "dedupe + newest first, got \(s1.history)")
s1.journal("live partial text")
s1.flush()
check(FileManager.default.fileExists(atPath: tmp.appendingPathComponent("current.txt").path), "journal file written")

let s2 = TranscriptStore(directory: tmp)
check(s2.recoveredText == "live partial text", "journal recovered, got \(String(describing: s2.recoveredText))")
check(s2.history.first == "live partial text", "recovered text prepended to history")
check(!FileManager.default.fileExists(atPath: tmp.appendingPathComponent("current.txt").path), "journal removed after recovery")

for i in 0..<60 { s2.addHistory("item \(i)") }
check(s2.history.count == 50, "history capped at 50, got \(s2.history.count)")
check(s2.history.first == "item 59", "newest entry first after cap")

let before = s2.history.count
s2.removeHistory(at: 0)
check(s2.history.count == before - 1 && s2.history.first == "item 58", "remove at index")
s2.removeHistory("item 57")
check(!s2.history.contains("item 57"), "remove by text")

let textExport = String(data: s2.exportData(json: false), encoding: .utf8) ?? ""
check(textExport.contains("item 56") && textExport.contains("\n\n"), "text export")
let jsonExport = s2.exportData(json: true)
check((try? JSONDecoder().decode([String].self, from: jsonExport))?.count == s2.history.count, "json export")

s2.clearHistory()
check(s2.history.isEmpty, "clear history")
let s3 = TranscriptStore(directory: tmp)
check(s3.history.isEmpty, "clear persisted")
s3.journal("a")
s3.journal("b")
s3.flush()
let s4 = TranscriptStore(directory: tmp)
check(s4.recoveredText == "b", "throttled journal flush keeps latest, got \(String(describing: s4.recoveredText))")

print(failures == 0 ? "ALL LOGIC TESTS PASSED (\(checks) checks)" : "\(failures) FAILURES / \(checks) checks")
exit(failures == 0 ? 0 : 1)
