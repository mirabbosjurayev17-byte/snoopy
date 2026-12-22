import AppKit
import Foundation

/// Soft start/stop chimes in several selectable styles.
final class SoundPlayer {
    static let shared = SoundPlayer()
    private var current: NSSound?

    func playStart() { play("start") }
    func playStop() { play("stop") }

    /// Plays start then stop so the user can hear the selected style.
    func preview() {
        play("start", force: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { [weak self] in
            self?.play("stop", force: true)
        }
    }

    private func play(_ part: String, force: Bool = false) {
        if !force && !SettingsStore.shared.soundEnabled { return }
        let style = SettingsStore.shared.soundStyle.rawValue
        let url = Bundle.main.url(forResource: "\(style)_\(part)", withExtension: "wav", subdirectory: "sounds")
            ?? Bundle.main.url(forResource: "\(style)_\(part)", withExtension: "wav")
        guard let url, let sound = NSSound(contentsOf: url, byReference: false) else { return }
        sound.volume = 0.85
        current?.stop()
        current = sound
        sound.play()
    }
}
