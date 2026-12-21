import AppKit
import Foundation

/// Soft chimes for recording start/stop.
final class SoundPlayer {
    static let shared = SoundPlayer()

    private var startSound: NSSound?
    private var stopSound: NSSound?

    private init() {
        startSound = load("start")
        stopSound = load("stop")
        startSound?.volume = 0.75
        stopSound?.volume = 0.7
    }

    private func load(_ name: String) -> NSSound? {
        let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "sounds")
            ?? Bundle.main.url(forResource: name, withExtension: "wav")
        guard let url else { return nil }
        return NSSound(contentsOf: url, byReference: false)
    }

    func playStart() {
        guard SettingsStore.shared.soundEnabled else { return }
        startSound?.stop()
        startSound?.play()
    }

    func playStop() {
        guard SettingsStore.shared.soundEnabled else { return }
        stopSound?.stop()
        stopSound?.play()
    }
}
