import AVFoundation
import CoreAudio
import Foundation

/// Captures a microphone through CoreAudio (AUHAL/IOProc), so a specific input device can be chosen
/// (built-in mic vs Bluetooth headset). Delivers 16 kHz mono float32 chunks and a smoothed level.
/// Recovers automatically from device changes and reports `onStalled` if no audio arrives.
final class AudioRecorder {
    var onChunk: (([Float]) -> Void)?
    var onLevel: ((Float) -> Void)?
    var onError: ((String) -> Void)?
    var onStalled: (() -> Void)?

    private(set) var isRecording = false
    private(set) var currentDevice: AudioInputDevice?

    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false
    )!
    private let ioQueue = DispatchQueue(label: "com.abbos.snoopy.audio", qos: .userInteractive)
    private var deviceID: AudioDeviceID = 0
    private var procID: AudioDeviceIOProcID?
    private var converter: AVAudioConverter?
    private var defaultListener: AudioObjectPropertyListenerBlock?
    private var aliveListener: AudioObjectPropertyListenerBlock?
    private var watchdog: Timer?
    private let lock = NSLock()
    private var lastChunkAt = Date()
    private var restartAttempts = 0
    private var smoothedLevel: Float = 0
    private var lastLevelAt = Date.distantPast
    private var stopping = false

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

    // MARK: - Start / stop

    func start() throws {
        guard !isRecording else { return }
        let preferred = SettingsStore.shared.microphoneUID
        guard let device = AudioDevices.currentInput(preferredUID: preferred) else {
            throw NSError(domain: "Snoopy", code: 1, userInfo: [NSLocalizedDescriptionKey: "Mikrofon topilmadi"])
        }
        stopping = false
        isRecording = true
        do {
            try startDevice(device)
        } catch {
            isRecording = false
            throw error
        }
        lock.lock()
        lastChunkAt = Date()
        restartAttempts = 0
        smoothedLevel = 0
        lock.unlock()
        installObservers(deviceID: device.id)
        watchdog = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stop() {
        stopping = true
        isRecording = false
        removeObservers()
        watchdog?.invalidate()
        watchdog = nil
        teardownDevice()
        lock.lock()
        smoothedLevel = 0
        lock.unlock()
        DispatchQueue.main.async { [weak self] in self?.onLevel?(0) }
    }

    // MARK: - CoreAudio device

    private func startDevice(_ device: AudioInputDevice) throws {
        guard var asbd = AudioDevices.streamFormat(deviceID: device.id) else {
            throw NSError(domain: "Snoopy", code: 2, userInfo: [NSLocalizedDescriptionKey: "Mikrofon formati oʻqilmadi"])
        }
        guard let inputFormat = AVAudioFormat(streamDescription: &asbd),
              let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw NSError(domain: "Snoopy", code: 3, userInfo: [NSLocalizedDescriptionKey: "Mikrofon formati qoʻllanmadi"])
        }
        converter.sampleRateConverterQuality = AVAudioQuality.medium.rawValue
        let bytesPerFrame = max(1, Int(asbd.mBytesPerFrame))
        let target = targetFormat
        let lock = self.lock

        var proc: AudioDeviceIOProcID?
        let createStatus = AudioDeviceCreateIOProcIDWithBlock(&proc, device.id, ioQueue) { [weak self] _, inputData, _, _, _ in
            guard let self else { return }
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inputData))
            guard let first = list.first, first.mData != nil, first.mDataByteSize > 0 else { return }
            let frames = Int(first.mDataByteSize) / bytesPerFrame
            guard frames > 0,
                  let inBuf = AVAudioPCMBuffer(pcmFormat: inputFormat, bufferListNoCopy: inputData, deallocator: nil) else { return }
            inBuf.frameLength = AVAudioFrameCount(frames)
            let capacity = AVAudioFrameCount(Double(frames) * target.sampleRate / inputFormat.sampleRate) + 64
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
                return inBuf
            }
            if (status == .haveData || status == .inputRanDry), out.frameLength > 0,
               let channel = out.floatChannelData?[0] {
                let samples = Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
                self.process(samples: samples, lock: lock)
            }
        }
        guard createStatus == noErr, let proc else {
            throw NSError(domain: "Snoopy", code: 4, userInfo: [NSLocalizedDescriptionKey: "IOProc yaratilmadi (\(createStatus))"])
        }
        let startStatus = AudioDeviceStart(device.id, proc)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(device.id, proc)
            throw NSError(domain: "Snoopy", code: 5, userInfo: [NSLocalizedDescriptionKey: "Mikrofon ishga tushmadi (\(startStatus))"])
        }
        self.deviceID = device.id
        self.procID = proc
        self.converter = converter
        self.currentDevice = device
    }

    private func process(samples: [Float], lock: NSLock) {
        lock.lock()
        lastChunkAt = Date()
        restartAttempts = 0
        var sum: Float = 0
        for s in samples { sum += s * s }
        let rms = sqrt(sum / Float(max(1, samples.count)))
        let db = 20 * log10(max(rms, 1e-6))
        let normalized = max(0, min(1, (db + 55) / 50))
        smoothedLevel = smoothedLevel * 0.65 + normalized * 0.35
        let level = smoothedLevel
        let now = Date()
        let emitLevel = now.timeIntervalSince(lastLevelAt) >= 0.045
        if emitLevel { lastLevelAt = now }
        lock.unlock()

        onChunk?(samples)
        if emitLevel { onLevel?(level) }
    }

    private func teardownDevice() {
        if let proc = procID, deviceID != 0 {
            AudioDeviceStop(deviceID, proc)
            AudioDeviceDestroyIOProcID(deviceID, proc)
        }
        procID = nil
        deviceID = 0
        converter = nil
        currentDevice = nil
    }

    // MARK: - Observers / recovery

    private func installObservers(deviceID: AudioDeviceID) {
        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isRecording else { return }
            if SettingsStore.shared.microphoneUID.isEmpty {
                DispatchQueue.main.async { self.restart() }
            }
        }
        defaultListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultAddress, DispatchQueue.main, block)

        var aliveAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsAlive,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let aliveBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isRecording else { return }
            if !AudioDevices.isAlive(deviceID) {
                DispatchQueue.main.async { self.restart() }
            }
        }
        aliveListener = aliveBlock
        AudioObjectAddPropertyListenerBlock(deviceID, &aliveAddress, DispatchQueue.main, aliveBlock)
    }

    private func removeObservers() {
        if let block = defaultListener {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultInputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main, block)
        }
        if let block = aliveListener, deviceID != 0 {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsAlive,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &address, DispatchQueue.main, block)
        }
        defaultListener = nil
        aliveListener = nil
    }

    private func restart() {
        guard isRecording, !stopping else { return }
        removeObservers()
        teardownDevice()
        guard let device = AudioDevices.currentInput(preferredUID: SettingsStore.shared.microphoneUID) else { return }
        do {
            try startDevice(device)
            lock.lock()
            lastChunkAt = Date()
            lock.unlock()
            installObservers(deviceID: device.id)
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
            restart()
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
