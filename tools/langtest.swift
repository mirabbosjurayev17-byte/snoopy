import Foundation

func runFile(modelsDir: String, audioPath: String, langs: String, beam: UInt32) -> String {
    let asr = try! Data(contentsOf: URL(fileURLWithPath: modelsDir + "/uz.tzf"))
    let vad = try! Data(contentsOf: URL(fileURLWithPath: modelsDir + "/silero_vad.onnx"))
    let para = try! Data(contentsOf: URL(fileURLWithPath: modelsDir + "/tinypar.tpar"))
    var err = [CChar](repeating: 0, count: 256)
    let m: OpaquePointer? = asr.withUnsafeBytes { ap in
        vad.withUnsafeBytes { vp in
            tinyasr_load(ap.bindMemory(to: UInt8.self).baseAddress, asr.count, vp.bindMemory(to: UInt8.self).baseAddress, vad.count, &err, 256)
        }
    }
    guard let m else { fatalError("load failed: \(String(cString: err))") }
    defer { tinyasr_free(m) }
    _ = para.withUnsafeBytes { tinyasr_set_para(m, $0.bindMemory(to: UInt8.self).baseAddress, para.count, &err, 256) }
    tinyasr_set_threads(m, 4)
    let raw = try! Data(contentsOf: URL(fileURLWithPath: audioPath))
    let n = raw.count / 4
    var pcm = [Float](repeating: 0, count: n)
    raw.withUnsafeBytes { src in pcm.withUnsafeMutableBytes { dst in dst.copyMemory(from: src) } }
    let f = tinyasr_file_new(m, langs, beam)!
    defer { tinyasr_file_free(f) }
    pcm.withUnsafeBufferPointer { p in tinyasr_file_push(f, p.baseAddress, p.count) }
    tinyasr_file_finish(f)
    var out: [String] = []
    while let j = tinyasr_file_next(f) {
        let s = String(cString: j)
        if let data = s.data(using: .utf8), let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            for w in arr { if let t = w["text"] as? String { out.append(t) } }
        }
    }
    return out.joined(separator: " ")
}

let a = CommandLine.arguments
guard a.count >= 4 else { print("usage: langtest modelsDir audio.f32 langs"); exit(1) }
print("[\(a[3])] \(runFile(modelsDir: a[1], audioPath: a[2], langs: a[3], beam: 4))")
