import Foundation

private func monotonicClock() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0
}

/// Reads a mono 16-bit PCM WAV file.
func readWAV(_ path: String) throws -> [Float] {
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    guard data.count > 44, data.prefix(4) == Data("RIFF".utf8), data[8..<12] == Data("WAVE".utf8) else {
        throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "not a WAV file"])
    }
    var pos = 12
    var channels = 0
    var sampleRate = 0
    var bits = 0
    while pos + 8 <= data.count {
        let id = String(data: data[pos..<pos + 4], encoding: .ascii) ?? ""
        let size = Int(data[pos + 4]) | Int(data[pos + 5]) << 8 | Int(data[pos + 6]) << 16 | Int(data[pos + 7]) << 24
        let body = pos + 8
        if id == "fmt " {
            channels = Int(data[body + 2]) | Int(data[body + 3]) << 8
            sampleRate = Int(data[body + 4]) | Int(data[body + 5]) << 8 | Int(data[body + 6]) << 16 | Int(data[body + 7]) << 24
            bits = Int(data[body + 14]) | Int(data[body + 15]) << 8
        } else if id == "data" {
            guard channels == 1, sampleRate == 16000, bits == 16 else {
                throw NSError(domain: "test", code: 2, userInfo: [NSLocalizedDescriptionKey: "need mono 16k 16-bit WAV, got ch=\(channels) sr=\(sampleRate) bits=\(bits)"])
            }
            let end = min(body + size, data.count)
            var out: [Float] = []
            out.reserveCapacity((end - body) / 2)
            var i = body
            while i + 1 < end {
                let v = Int16(bitPattern: UInt16(data[i]) | UInt16(data[i + 1]) << 8)
                out.append(Float(v) / 32768.0)
                i += 2
            }
            return out
        }
        pos = body + size + (size & 1)
    }
    throw NSError(domain: "test", code: 3, userInfo: [NSLocalizedDescriptionKey: "no data chunk"])
}

guard CommandLine.arguments.count >= 4 else {
    print("usage: engine_test <modelsDir> <speech.wav> <minSeconds>")
    exit(2)
}
let modelsDir = CommandLine.arguments[1]
let wavPath = CommandLine.arguments[2]
let minSeconds = Double(CommandLine.arguments[3]) ?? 45

let clip = try readWAV(wavPath)
var pcm: [Float] = []
while Double(pcm.count) / 16000.0 < minSeconds { pcm.append(contentsOf: clip) }
let duration = Double(pcm.count) / 16000.0
print("audio: \(String(format: "%.1f", duration)) s (clip \(String(format: "%.1f", Double(clip.count) / 16000.0)) s)")

let asr = try Data(contentsOf: URL(fileURLWithPath: modelsDir + "/uz.tzf"))
let vad = try Data(contentsOf: URL(fileURLWithPath: modelsDir + "/silero_vad.onnx"))
let para = try Data(contentsOf: URL(fileURLWithPath: modelsDir + "/tinypar.tpar"))
var err = [CChar](repeating: 0, count: 256)
let models: OpaquePointer? = asr.withUnsafeBytes { ap in
    vad.withUnsafeBytes { vp in
        tinyasr_load(ap.bindMemory(to: UInt8.self).baseAddress, asr.count, vp.bindMemory(to: UInt8.self).baseAddress, vad.count, &err, 256)
    }
}
guard let m = models else {
    print("FAIL: model load: \(String(cString: err))")
    exit(1)
}
_ = para.withUnsafeBytes { tinyasr_set_para(m, $0.bindMemory(to: UInt8.self).baseAddress, para.count, &err, 256) }
tinyasr_set_threads(m, 4)

let start = Date()
guard let s = tinyasr_session_new(m, "en", "en", monotonicClock, 4, 0) else {
    print("FAIL: session")
    exit(1)
}
var words: [String] = []
func handle(_ json: UnsafePointer<CChar>?) {
    guard let json else { return }
    guard let data = String(cString: json).data(using: .utf8),
          let events = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
    for e in events {
        guard let type = e["type"] as? String else { continue }
        if type == "commit" || type == "replace" {
            if let ws = e["words"] as? [[String: Any]] {
                if type == "replace" { words = [] }
                for w in ws { if let t = w["text"] as? String, t != "\n", t != "\n\n" { words.append(t) } }
            }
        }
    }
}
for chunk in pcm.chunked(320) {
    chunk.withUnsafeBufferPointer { handle(tinyasr_session_push(s, $0.baseAddress, $0.count)) }
}
handle(tinyasr_session_finish(s))
tinyasr_session_free(s)
tinyasr_free(m)
let elapsed = Date().timeIntervalSince(start)
let ratio = duration / elapsed
let wordCount = words.count
print("elapsed: \(String(format: "%.1f", elapsed)) s, speed: \(String(format: "%.1f", ratio))x realtime, words: \(wordCount)")
print("text: \(words.prefix(30).joined(separator: " ")) ...")

var ok = true
if wordCount < 30 { print("FAIL: too few words (\(wordCount))"); ok = false }
if ratio < 1.5 { print("FAIL: too slow (\(ratio)x realtime)"); ok = false }
print(ok ? "ENGINE LONG TEST PASSED" : "ENGINE LONG TEST FAILED")
exit(ok ? 0 : 1)

extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
