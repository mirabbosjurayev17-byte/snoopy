import AppKit
import Foundation

/// Command-line mode of the main binary: `snoopy transcribe <file> [...]`.
enum CLI {
    static func shouldRun(_ args: [String]) -> Bool {
        guard args.count > 1 else { return false }
        return ["transcribe", "help", "--help", "-h", "version", "--version"].contains(args[1])
    }

    static func run(_ args: [String]) -> Int32 {
        guard let command = args.first else { return 1 }
        switch command {
        case "help", "--help", "-h":
            print(usage)
            return 0
        case "version", "--version":
            let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
            let plistURL = exe.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Info.plist")
            let version = (NSDictionary(contentsOf: plistURL)?["CFBundleShortVersionString"] as? String)
                ?? (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
            print("Snoopy \(version)")
            return 0
        case "transcribe":
            return runTranscribe(Array(args.dropFirst()))
        default:
            print(usage)
            return 1
        }
    }

    private static let usage = """
    Snoopy — lokal macOS dictation

    Foydalanish:
      snoopy transcribe <fayl> [fayl...] [opsiyalar]

    Opsiyalar:
      --lang <auto|uz-Latn|uz-Cyrl|uz-Latin-Russian|en>   Til rejimi (default: sozlamalardan)
      --copy        Natijani clipboard'ga nusxalash
      --history     Natijani Snoopy tarixiga saqlash
      --json        JSON ko'rinishida chiqarish
      --no-smart    Ovozli buyruqlar/smart formatlashni o'chirish
      -h, --help    Yordam

    Misol:
      snoopy transcribe voice.ogg --copy --history
      snoopy transcribe meeting.m4a --lang auto > matn.txt
    """

    private static func runTranscribe(_ rawArgs: [String]) -> Int32 {
        var files: [URL] = []
        var language: LanguageMode = SettingsStore.shared.language
        var copy = false
        var saveHistory = false
        var json = false
        var smart = true

        var i = 0
        while i < rawArgs.count {
            let arg = rawArgs[i]
            switch arg {
            case "--copy": copy = true
            case "--history": saveHistory = true
            case "--json": json = true
            case "--no-smart": smart = false
            case "--lang":
                i += 1
                guard i < rawArgs.count, let mode = LanguageMode(rawValue: rawArgs[i]) else {
                    fputs("Xato: --lang qiymati notoʻgʻri\n", stderr)
                    return 2
                }
                language = mode
            default:
                if arg.hasPrefix("-") {
                    fputs("Xato: nomaʻlum opsiya \(arg)\n", stderr)
                    return 2
                }
                files.append(URL(fileURLWithPath: arg))
            }
            i += 1
        }
        guard !files.isEmpty else {
            fputs("Xato: fayl koʻrsatilmagan\n\n\(usage)\n", stderr)
            return 2
        }

        let settings = SettingsStore.shared
        let mode = PowerSource.effectiveMode(fastMode: settings.fastMode, powerSaver: settings.powerSaver)
        var exitCode: Int32 = 0
        var outputs: [String] = []
        var jsonItems: [[String: Any]] = []

        for url in files {
            guard FileManager.default.fileExists(atPath: url.path) else {
                fputs("Xato: fayl topilmadi: \(url.path)\n", stderr)
                exitCode = 1
                continue
            }
            do {
                let result = try FileTranscriber.transcribe(
                    url: url, language: language, phrases: settings.phraseList,
                    replacements: settings.replacements, beam: mode.beam, smartFormatting: smart
                )
                outputs.append(result.text)
                if json {
                    jsonItems.append([
                        "file": url.path,
                        "language": result.language,
                        "duration": result.duration,
                        "elapsed": result.elapsed,
                        "text": result.text,
                    ])
                } else {
                    print(result.text)
                }
                if saveHistory {
                    TranscriptStore.shared.addHistory(result.text, source: "file")
                }
                SnoopyLog.info("file transcribed: ext=\(url.pathExtension.lowercased()) duration=\(Int(result.duration))s chars=\(result.text.count)")
            } catch {
                fputs("Xato (\(url.lastPathComponent)): \(error.localizedDescription)\n", stderr)
                SnoopyLog.error("file transcribe failed: \(error.localizedDescription)")
                exitCode = 1
            }
        }

        if json, !jsonItems.isEmpty {
            if let data = try? JSONSerialization.data(withJSONObject: jsonItems, options: [.prettyPrinted, .sortedKeys]),
               let str = String(data: data, encoding: .utf8) {
                print(str)
            }
        }
        if copy, !outputs.isEmpty {
            TextInserter.copyToClipboard(outputs.joined(separator: "\n\n"))
        }
        return exitCode
    }
}
