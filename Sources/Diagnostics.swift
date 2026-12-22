import AVFoundation
import Carbon
import CoreAudio
import Foundation

/// Collects a plain-text diagnostics report for troubleshooting (no transcript content).
enum Diagnostics {
    static func report() -> String {
        var lines: [String] = []
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        lines.append("Snoopy \(version) (\(build))")
        lines.append("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        #if arch(arm64)
        lines.append("Arch: arm64")
        #else
        lines.append("Arch: x86_64")
        #endif
        let pCores = PowerSource.performanceCores()
        let total = ProcessInfo.processInfo.activeProcessorCount
        lines.append("CPU: P=\(pCores) total=\(total) tinyasr threads=\(PowerSource.recommendedThreads())")
        lines.append("Power: \(PowerSource.isOnBattery() ? "battery" : "AC")")
        let store = SettingsStore.shared
        let mode = PowerSource.effectiveMode(fastMode: store.fastMode, powerSaver: store.powerSaver)
        lines.append("Mode: lang=\(store.language.rawValue) beam=\(mode.beam) lowCPU=\(mode.lowCPU) fastMode=\(store.fastMode) powerSaver=\(store.powerSaver)")
        lines.append("Features: sound=\(store.soundEnabled) haptic=\(store.hapticEnabled) smart=\(store.smartFormatting) aiCleanup=\(store.aiCleanupEnabled)")
        lines.append("AI cleanup: llama=\(AICleanup.shared.hasLlama ? (AICleanup.findLlamaCLI() ?? "yes") : "missing") model=\(AICleanup.shared.hasModel ? "ready" : "missing")")
        let lastCheck = UserDefaults.standard.double(forKey: "lastUpdateCheck")
        let lastText = lastCheck > 0 ? ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: lastCheck)) : "never"
        lines.append("Updates: channel=\(store.updateChannel.rawValue) lastCheck=\(lastText)")
        lines.append("")

        lines.append("Permissions:")
        let micStatus: String
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: micStatus = "authorized"
        case .denied: micStatus = "denied"
        case .restricted: micStatus = "restricted"
        case .notDetermined: micStatus = "not determined"
        @unknown default: micStatus = "unknown"
        }
        lines.append("  Microphone: \(micStatus)")
        lines.append("  Accessibility: \(TextInserter.isTrusted ? "authorized" : "not authorized")")
        lines.append("  Secure input: \(IsSecureEventInputEnabled() ? "active" : "inactive")")
        lines.append("")

        lines.append("Audio:")
        lines.append("  Preferred: \(store.microphoneUID.isEmpty ? "(system default)" : store.microphoneUID)")
        if let current = AudioDevices.currentInput(preferredUID: store.microphoneUID) {
            lines.append("  Current: \(current.name) [\(current.uid)] \(Int(current.sampleRate)) Hz \(current.channels) ch")
        }
        for d in AudioDevices.inputs() {
            lines.append("  Device: \(d.name) [\(d.uid)] \(Int(d.sampleRate)) Hz \(d.channels) ch")
        }
        lines.append("  ffmpeg: \(FileTranscriber.findFFmpeg() ?? "missing (AVFoundation fallback)")")
        lines.append("")

        lines.append("Models:")
        if let dir = Transcriber.modelsDirectory() {
            lines.append("  dir: \(dir.path)")
            let fm = FileManager.default
            for name in ["uz.tzf", "silero_vad.onnx", "tinypar.tpar", "tinylid.bin"] {
                let path = dir.appendingPathComponent(name).path
                if let attrs = try? fm.attributesOfItem(atPath: path), let size = attrs[.size] as? Int {
                    lines.append("  \(name): \(size / 1024) KiB")
                } else {
                    lines.append("  \(name): missing")
                }
            }
        } else {
            lines.append("  models directory not found")
        }
        lines.append("  tinyasr version: \(tinyasr_version())")
        lines.append("")

        lines.append("Storage:")
        lines.append("  history entries: \(TranscriptStore.shared.history.count)")
        lines.append("  support dir: \(TranscriptStore.shared.history.isEmpty ? "-" : "~/Library/Application Support/Snoopy")")
        lines.append("  log: \(SnoopyLog.fileURL.path) enabled=\(store.loggingEnabled)")
        lines.append("")

        lines.append("Recent errors:")
        let errors = AppState.shared.recentErrors
        if errors.isEmpty {
            lines.append("  (none)")
        } else {
            lines.append(contentsOf: errors.prefix(10).map { "  \($0)" })
        }
        return lines.joined(separator: "\n")
    }
}
