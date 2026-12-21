import AVFoundation
import Foundation

/// Captures a microphone (system default or a chosen device) and delivers 16 kHz mono float32 chunks.
/// Recovers automatically from input-device changes (e.g. Bluetooth headset switching profiles) and
/// reports `onStalled` if no audio arrives for several seconds.
final class AudioRecorder {
    var onChunk: (([Float]) -> Void)?
    var onError: ((String) -> Void)?
    var onStalled: (() -> Void)?

    private var engine: AVAudioEngine?
    private var converter: AVAudioConverter?
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false
    )!
    private(set) var isRecording = false

    private var configObserver: NSObjectProtocol?
    private var watchdog: Timer?
    private let lock = NSLock()
    private var lastChunkAt = Date()
    private var restartAttempts = 0

    static var microphoneAuthorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    static func requestMicrophone(_ completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        default:
            completion(false)
        }
    }

    func start() throws {
        guard !isRecording else { return }
        isRecording = true
        do {
            try startEngine()
        } catch {
            isRecording = false
            throw error
        }
        lock.lock()
        lastChunkAt = Date()
        restartAttempts = 0
        lock.unlock()

        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, self.isRecording, let current = self.engine,
                  let changed = note.object as AnyObject?, changed === current else { return }
            self.restartEngine()
        }
        watchdog = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stop() {
        isRecording = false
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        configObserver = nil
        watchdog?.invalidate()
        watchdog = nil
        teardownEngine()
    }

    // MARK: - Engine

    private func startEngine() throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode

        let hw = input.outputFormat(forBus: 0)
        guard hw.sampleRate > 0, hw.channelCount > 0,
              let converter = AVAudioConverter(from: hw, to: targetFormat) else {
            throw NSError(domain: "Snoopy", code: 1, userInfo: [NSLocalizedDescriptionKey: "Mikrofon topilmadi"])
        }
        converter.sampleRateConverterQuality = AVAudioQuality.medium.rawValue
        let target = targetFormat
        let lock = self.lock
        input.installTap(onBus: 0, bufferSize: 1024, format: hw) { [weak self] buffer, _ in
            guard let self else { return }
            let ratio = target.sampleRate / hw.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            var error: NSError?
            var fed = false
            let status = converter.convert(to: out, error: &error) { _, outStatus in
                if fed {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                fed = true
                outStatus.pointee = .haveData
                return buffer
            }
            if (status == .haveData || status == .inputRanDry), out.frameLength > 0,
               let channel = out.floatChannelData?[0] {
                let samples = Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
                lock.lock()
                self.lastChunkAt = Date()
                self.restartAttempts = 0
                lock.unlock()
                self.onChunk?(samples)
            }
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        self.engine = engine
        self.converter = converter
    }

    private func teardownEngine() {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        converter = nil
    }

    private func restartEngine() {
        guard isRecording else { return }
        teardownEngine()
        do {
            try startEngine()
            lock.lock()
            lastChunkAt = Date()
            lock.unlock()
        } catch {
            // The watchdog will retry and eventually report a stall.
        }
    }

    private func tick() {
        guard isRecording else { return }
        lock.lock()
        let silentFor = Date().timeIntervalSince(lastChunkAt)
        lock.unlock()
        guard silentFor > 2.0 else { return }

        lock.lock()
        restartAttempts += 1
        let attempts = restartAttempts
        lock.unlock()

        if attempts <= 3 {
            restartEngine()
            lock.lock()
            lastChunkAt = Date()
            lock.unlock()
        } else {
            watchdog?.invalidate()
            watchdog = nil
            let handler = onStalled
            stop()
            handler?()
        }
    }
}
