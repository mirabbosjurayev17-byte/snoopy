import AVFoundation
import Foundation

enum FileTranscribeError: LocalizedError {
    case unreadable(String)
    case noAudio
    case decodeFailed(String)
    case modelMissing(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let name): return "Faylni oʻqib boʻlmadi: \(name)"
        case .noAudio: return "Faylda audio topilmadi"
        case .decodeFailed(let reason): return "Audioni ochib boʻlmadi: \(reason)"
        case .modelMissing(let name): return "Model topilmadi: \(name)"
        }
    }
}

/// Transcribes audio/video files with tinyasr's file API (full-context, streaming decode).
final class FileTranscriber {
    struct Result {
        let text: String
        let language: String
        let duration: Double
        let elapsed: Double
    }

    private static let ffmpegCandidates = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]

    static func findFFmpeg() -> String? {
        if ProcessInfo.processInfo.environment["SNOOPY_NO_FFMPEG"] == "1" { return nil }
        for path in ffmpegCandidates where FileManager.default.isExecutableFile(atPath: path) { return path }
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            for dir in envPath.split(separator: ":") {
                let candidate = "\(dir)/ffmpeg"
                if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
            }
        }
        return nil
    }

    static func transcribe(
        url: URL,
        language: LanguageMode,
        phrases: [String],
        replacements: String,
        beam: UInt32,
        smartFormatting: Bool,
        progress: ((Double) -> Void)? = nil
    ) throws -> Result {
        let start = Date()
        guard let dir = Transcriber.modelsDirectory() else {
            throw FileTranscribeError.modelMissing("Resources/models")
        }
        let asrData = try Data(contentsOf: dir.appendingPathComponent("uz.tzf"))
        let vadData = try Data(contentsOf: dir.appendingPathComponent("silero_vad.onnx"))
        let paraData = try Data(contentsOf: dir.appendingPathComponent("tinypar.tpar"))
        let lidData = try? Data(contentsOf: dir.appendingPathComponent("tinylid.bin"))

        var err = [CChar](repeating: 0, count: 256)
        let models: OpaquePointer? = asrData.withUnsafeBytes { ap in
            vadData.withUnsafeBytes { vp in
                tinyasr_load(
                    ap.bindMemory(to: UInt8.self).baseAddress, asrData.count,
                    vp.bindMemory(to: UInt8.self).baseAddress, vadData.count,
                    &err, err.count
                )
            }
        }
        guard let models else { throw FileTranscribeError.modelMissing("ASR: \(String(cString: err))") }
        defer { tinyasr_free(models) }
        _ = paraData.withUnsafeBytes { tinyasr_set_para(models, $0.bindMemory(to: UInt8.self).baseAddress, paraData.count, &err, err.count) }
        tinyasr_set_threads(models, PowerSource.recommendedThreads())

        // Language: fixed, or detected once from the first ~20 s with tinylid.
        var chosenLang: String
        switch language {
        case .auto: chosenLang = "uz-Latin-Russian" // may be replaced after detection
        case .mixed: chosenLang = "uz-Latin-Russian"
        case .uzbekLatin: chosenLang = "uz-Latn"
        case .uzbekCyrillic: chosenLang = "uz-Cyrl"
        case .english: chosenLang = "en"
        }

        var file: OpaquePointer?
        var words: [Transcriber.Word] = []
        var totalSamples = 0
        var earlyBuffer: [Float] = []
        var detected = (language != .auto)
        let earlyLimit = 16000 * 20

        func drainFile() {
            guard let f = file else { return }
            while let json = tinyasr_file_next(f) {
                let str = String(cString: json)
                guard let data = str.data(using: .utf8),
                      let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { continue }
                for w in arr {
                    guard let text = w["text"] as? String else { continue }
                    words.append(Transcriber.Word(text: text, join: w["join"] as? Bool ?? false))
                }
            }
        }

        func openFile(lang: String) {
            let f = tinyasr_file_new(models, lang, beam)
            file = f
            if let f, !phrases.isEmpty {
                let title = phrases.joined(separator: ", ")
                title.withCString { tinyasr_file_set_context(f, $0, nil, nil, 0) }
            }
        }

        func detectLanguage() {
            guard let lidData, !lidData.isEmpty else { return }
            let lid: OpaquePointer? = lidData.withUnsafeBytes { ptr in
                tinylid_load(ptr.bindMemory(to: UInt8.self).baseAddress, lidData.count)
            }
            guard let lid else { return }
            defer { tinylid_free(lid) }
            _ = vadData.withUnsafeBytes { tinylid_set_vad(lid, $0.bindMemory(to: UInt8.self).baseAddress, vadData.count) }
            let n = earlyBuffer.count
            guard n >= 8000 else { return }
            var speech = [Float](repeating: 0, count: n)
            let speechCount: Int = earlyBuffer.withUnsafeBufferPointer { src in
                speech.withUnsafeMutableBufferPointer { dst in
                    Int(tinylid_speech(lid, src.baseAddress, n, dst.baseAddress))
                }
            }
            guard speechCount >= 8000 else { return }
            let count = Int(tinylid_num_languages(lid))
            var probs = [Float](repeating: 0, count: count)
            let rc: Int32 = speech.withUnsafeBufferPointer { sp in
                probs.withUnsafeMutableBufferPointer { pp in
                    tinylid_predict(lid, sp.baseAddress, speechCount, 16000, 0, pp.baseAddress)
                }
            }
            guard rc == 0 else { return }
            var iUz = -1, iRu = -1, iEn = -1
            for i in 0..<count {
                guard let p = tinylid_language(lid, UInt32(i)) else { continue }
                switch String(cString: p) {
                case "uz": iUz = i
                case "ru": iRu = i
                case "en": iEn = i
                default: break
                }
            }
            guard iUz >= 0, iRu >= 0, iEn >= 0 else { return }
            let total = probs[iUz] + probs[iRu] + probs[iEn]
            guard total > 0.25 else { return }
            let pEn = probs[iEn] / total
            let pUzRu = (probs[iUz] + probs[iRu]) / total
            chosenLang = (pEn >= 0.72 && pEn > pUzRu) ? "en" : "uz-Latin-Russian"
        }

        func pushSamples(_ samples: [Float]) {
            totalSamples += samples.count
            if !detected {
                earlyBuffer.append(contentsOf: samples)
                if earlyBuffer.count >= earlyLimit {
                    detectLanguage()
                    detected = true
                    openFile(lang: chosenLang)
                    earlyBuffer.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
                    earlyBuffer.removeAll(keepingCapacity: false)
                    drainFile()
                }
                return
            }
            samples.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
            drainFile()
            if let f = file, totalSamples % 16000 < 4096 {
                let pos = Double(tinyasr_file_position(f))
                DispatchQueue.main.async { progress?(pos) }
            }
        }

        try streamAudio(url: url) { chunk in pushSamples(chunk) }

        if !detected {
            if earlyBuffer.count >= 8000 { detectLanguage() }
            detected = true
            openFile(lang: chosenLang)
            earlyBuffer.withUnsafeBufferPointer { tinyasr_file_push(file, $0.baseAddress, $0.count) }
            earlyBuffer.removeAll(keepingCapacity: false)
        }
        if let f = file {
            tinyasr_file_finish(f)
            drainFile()
            tinyasr_file_free(f)
            file = nil
        }

        let duration = Double(totalSamples) / 16000.0
        var joined = ""
        var first = true
        for w in words {
            let isNewline = w.text == "\n" || w.text == "\n\n"
            let text = isNewline ? w.text : TextNormalizer.normalize(w.text)
            if first {
                first = false
            } else if !w.join && !text.hasPrefix("\n") && !joined.hasSuffix("\n") {
                joined += " "
            }
            joined += text
        }
        let rules = DictionaryRules.parse(replacements)
        let final = SmartText.processFinal(joined, rules: rules, enabled: smartFormatting)
        return Result(text: final, language: chosenLang, duration: duration, elapsed: Date().timeIntervalSince(start))
    }

    // MARK: - Decoding

    /// Streams mono 16 kHz float32 samples from any audio/video file (ffmpeg when available, AVFoundation otherwise).
    private static func streamAudio(url: URL, onChunk: ([Float]) -> Void) throws {
        if let ffmpeg = findFFmpeg() {
            try streamWithFFmpeg(ffmpeg: ffmpeg, url: url, onChunk: onChunk)
        } else {
            try streamWithAVFoundation(url: url, onChunk: onChunk)
        }
    }

    private static func streamWithFFmpeg(ffmpeg: String, url: URL, onChunk: ([Float]) -> Void) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = ["-v", "error", "-nostdin", "-i", url.path, "-vn", "-ac", "1", "-ar", "16000", "-f", "f32le", "-"]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
        } catch {
            throw FileTranscribeError.decodeFailed("ffmpeg ishga tushmadi")
        }
        let outHandle = outPipe.fileHandleForReading
        let errHandle = errPipe.fileHandleForReading
        var carry = Data()
        while true {
            let data = outHandle.availableData
            if data.isEmpty { break }
            carry.append(data)
            let usable = (carry.count / 4) * 4
            if usable > 0 {
                let chunk = carry.prefix(usable)
                var samples = [Float](repeating: 0, count: usable / 4)
                chunk.withUnsafeBytes { src in
                    samples.withUnsafeMutableBytes { dst in dst.copyMemory(from: src) }
                }
                onChunk(samples)
                carry.removeFirst(usable)
            }
        }
        let errData = errHandle.readDataToEndOfFile()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let msg = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw FileTranscribeError.decodeFailed(msg.isEmpty ? "ffmpeg xatosi (\(process.terminationStatus))" : String(msg.prefix(200)))
        }
    }

    private static func streamWithAVFoundation(url: URL, onChunk: ([Float]) -> Void) throws {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .audio).first else {
            throw FileTranscribeError.noAudio
        }
        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw FileTranscribeError.decodeFailed(error.localizedDescription)
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        guard reader.canAdd(output) else {
            throw FileTranscribeError.decodeFailed("AudioReader qoʻshilmadi")
        }
        reader.add(output)
        guard reader.startReading() else {
            throw FileTranscribeError.decodeFailed(reader.error?.localizedDescription ?? "Reader ishga tushmadi")
        }
        while reader.status == .reading {
            guard let sample = output.copyNextSampleBuffer() else { break }
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            guard length >= 4 else { continue }
            var data = [UInt8](repeating: 0, count: length)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: &data)
            let count = length / 4
            var samples = [Float](repeating: 0, count: count)
            data.withUnsafeBytes { src in
                samples.withUnsafeMutableBytes { dst in dst.copyMemory(from: UnsafeRawBufferPointer(start: src.baseAddress, count: count * 4)) }
            }
            onChunk(samples)
        }
        if reader.status == .failed {
            throw FileTranscribeError.decodeFailed(reader.error?.localizedDescription ?? "Dekodlash xatosi")
        }
    }
}
