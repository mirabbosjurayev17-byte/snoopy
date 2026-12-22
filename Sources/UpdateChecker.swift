import AppKit
import Foundation
import Security

/// In-app updater backed by GitHub Releases.
/// Downloads `Snoopy.zip`, verifies that the new bundle is signed by the same certificate as the
/// running app, swaps the bundle and relaunches. Downloads made with URLSession are not
/// quarantined by Gatekeeper, so self-signed updates install without any system warnings.
///
/// - Automatic check (launch + every 30 min while running, at most once per 6 hours):
///   silently installs a newer version and shows a short HUD hint before relaunching.
/// - Manual check (menu bar → «Yangilanishni tekshirish…»): shows dialogs.
/// - Rollback: the old bundle is kept for ~10 s after relaunch; if the new app does not start
///   and write its "healthy" marker in time, a detached helper restores the old bundle.
/// - Channels: stable (latest release) or beta (latest release including prereleases).
final class UpdateChecker {
    static let shared = UpdateChecker()
    static let repo = "mirabbosjurayev17-byte/snoopy"
    private let lastCheckKey = "lastUpdateCheck"
    private let pendingUpdateKey = "pendingUpdate"
    private let checkInterval: TimeInterval = 6 * 3600
    private let timerInterval: TimeInterval = 30 * 60
    private var periodicTimer: Timer?
    private var autoScheduled = false

    typealias Release = ReleaseInfo

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }

    // MARK: - Check

    /// Starts periodic checks: once on launch (after 4 s) and then every 30 minutes,
    /// as long as the last successful check is at least 6 hours old.
    func startPeriodicChecks() {
        checkAutomaticallyIfDue()
        periodicTimer?.invalidate()
        let timer = Timer(timeInterval: timerInterval, repeats: true) { [weak self] _ in
            self?.checkAutomaticallyIfDue()
        }
        RunLoop.main.add(timer, forMode: .common)
        periodicTimer = timer
    }

    func checkAutomaticallyIfDue() {
        let last = UserDefaults.standard.double(forKey: lastCheckKey)
        if Date().timeIntervalSince1970 - last < checkInterval { return }
        if AppState.shared.isRecording || autoScheduled { return }
        autoScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            guard let self else { return }
            self.autoScheduled = false
            if AppState.shared.isRecording { return }
            self.check(manual: false)
        }
    }

    private static func latestRequest() -> URLRequest {
        let channel = SettingsStore.shared.updateChannel
        let urlString: String
        switch channel {
        case .stable:
            urlString = "https://api.github.com/repos/\(repo)/releases/latest"
        case .beta:
            urlString = "https://api.github.com/repos/\(repo)/releases?per_page=20"
        }
        var request = URLRequest(url: URL(string: urlString)!)
        request.setValue("Snoopy/\(UpdateChecker.shared.currentVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        return request
    }

    private static func parseLatest(_ data: Data) -> ReleaseInfo? {
        switch SettingsStore.shared.updateChannel {
        case .stable: return ReleaseInfo.parse(data)
        case .beta: return ReleaseInfo.parseList(data)
        }
    }

    func check(manual: Bool) {
        if manual { AppState.shared.hud.showHint("Yangilanish tekshirilmoqda…") }
        URLSession.shared.dataTask(with: Self.latestRequest()) { [weak self] data, _, _ in
            guard let self else { return }
            guard let data, let release = Self.parseLatest(data) else {
                if manual {
                    DispatchQueue.main.async {
                        Self.showMessage(title: "Tekshirib boʻlmadi", text: "Internet aloqasini tekshiring yoki keyinroq urinib koʻring.")
                    }
                }
                return
            }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: self.lastCheckKey)
            let newer = ReleaseInfo.isVersion(release.version, newerThan: self.currentVersion)
            DispatchQueue.main.async {
                if newer {
                    if manual {
                        self.offerUpdate(release)
                    } else {
                        self.install(release, silent: true)
                    }
                } else if manual {
                    Self.showMessage(title: "Snoopy yangilangan", text: "Hozirgi versiya: \(self.currentVersion). Yangiroq versiya yoʻq.")
                }
            }
        }.resume()
    }

    // MARK: - UI

    private static func showMessage(title: String, text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func fail(_ message: String) {
        AppState.shared.hud.hideNow()
        Self.showMessage(title: "Yangilanish", text: message)
    }

    private func offerUpdate(_ release: Release) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Yangi versiya mavjud: \(release.version)"
        let notes = release.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        alert.informativeText = "Hozirgi versiya: \(currentVersion)." + (notes.isEmpty ? "" : "\n\n" + String(notes.prefix(500)))
        alert.addButton(withTitle: "Oʻrnatish")
        alert.addButton(withTitle: "Keyinroq")
        alert.addButton(withTitle: "GitHub'da ochish")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            install(release, silent: false)
        } else if response == .alertThirdButtonReturn {
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    // MARK: - Install

    func install(_ release: Release, silent: Bool = false) {
        if silent {
            print("SNOOPY_UPDATE: auto installing \(release.version)")
            fflush(stdout)
        }
        AppState.shared.hud.showHint(silent ? "Yangilanish yuklanmoqda…" : "Yuklanmoqda…")
        var request = URLRequest(url: release.zipURL)
        request.setValue("Snoopy/\(currentVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120
        URLSession.shared.downloadTask(with: request) { [weak self] tmp, _, error in
            guard let self else { return }
            guard let tmp, error == nil else {
                DispatchQueue.main.async {
                    if silent {
                        AppState.shared.hud.hideNow()
                        print("SNOOPY_UPDATE: download failed")
                        fflush(stdout)
                    } else {
                        self.fail("Yuklab boʻlmadi. Internet aloqasini tekshiring.")
                    }
                }
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let staged = try Self.prepareUpdate(zipURL: tmp)
                    print("SNOOPY_UPDATE: verified \(staged.path)")
                    fflush(stdout)
                    DispatchQueue.main.async { self.applyUpdate(staged: staged, silent: silent) }
                } catch {
                    DispatchQueue.main.async {
                        if silent {
                            AppState.shared.hud.hideNow()
                            print("SNOOPY_UPDATE: prepare failed: \(error.localizedDescription)")
                            fflush(stdout)
                        } else {
                            self.fail("Yangilanishni tekshirib boʻlmadi: \(error.localizedDescription)")
                        }
                    }
                }
            }
        }.resume()
    }

    enum UpdateError: LocalizedError {
        case unzipFailed, appNotFound, signatureMismatch

        var errorDescription: String? {
            switch self {
            case .unzipFailed: return "Arxivni ochib boʻlmadi"
            case .appNotFound: return "Arxivda Snoopy.app topilmadi"
            case .signatureMismatch: return "Imzo tekshiruvdan oʻtmadi"
            }
        }
    }

    /// Unzips into a temp dir, verifies the new app is signed by the same certificate as the
    /// running app (same designated requirement + bundle id), and returns the new .app URL.
    static func prepareUpdate(zipURL: URL) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SnoopyUpdate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zipURL.path, dir.path]
        try unzip.run()
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else { throw UpdateError.unzipFailed }

        let appURL = dir.appendingPathComponent("Snoopy.app")
        guard FileManager.default.fileExists(atPath: appURL.path) else { throw UpdateError.appNotFound }

        var selfCode: SecCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode else { throw UpdateError.signatureMismatch }
        var selfStatic: SecStaticCode?
        guard SecCodeCopyStaticCode(selfCode, [], &selfStatic) == errSecSuccess, let selfStatic else {
            throw UpdateError.signatureMismatch
        }
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(selfStatic, [], &requirement) == errSecSuccess, let requirement else {
            throw UpdateError.signatureMismatch
        }
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(appURL as CFURL, [], &staticCode) == errSecSuccess, let staticCode else {
            throw UpdateError.signatureMismatch
        }
        guard SecStaticCodeCheckValidity(staticCode, [], requirement) == errSecSuccess else {
            throw UpdateError.signatureMismatch
        }
        guard Bundle(url: appURL)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
            throw UpdateError.signatureMismatch
        }
        return appURL
    }

    private func applyUpdate(staged: URL, silent: Bool = false) {
        // Never swap the bundle while the user is dictating; retry in a couple of seconds.
        if AppState.shared.isRecording {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.applyUpdate(staged: staged, silent: silent)
            }
            return
        }
        let target = Bundle.main.bundleURL
        let parent = target.deletingLastPathComponent()
        let tempStaged = parent.appendingPathComponent(".SnoopyUpdate-\(UUID().uuidString).app")
        let backup = parent.appendingPathComponent(".SnoopyOld-\(UUID().uuidString).app")
        do {
            let newVersion = Bundle(url: staged)?.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            try FileManager.default.copyItem(at: staged, to: tempStaged)
            try FileManager.default.moveItem(at: target, to: backup)
            do {
                try FileManager.default.moveItem(at: tempStaged, to: target)
            } catch {
                try? FileManager.default.moveItem(at: backup, to: target)
                throw error
            }
            try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())

            // Rollback safety net: keep the backup; the new app writes a marker after it starts.
            let marker = FileManager.default.temporaryDirectory.appendingPathComponent("SnoopyUpdate-\(UUID().uuidString).ok")
            let pending: [String: String] = [
                "marker": marker.path,
                "backup": backup.path,
                "target": target.path,
                "version": newVersion,
            ]
            UserDefaults.standard.set(pending, forKey: pendingUpdateKey)
            spawnRollbackHelper(marker: marker, backup: backup, target: target)

            print("SNOOPY_UPDATE: installed")
            fflush(stdout)
            AppState.shared.hud.showHint("Yangilanish oʻrnatildi — qayta ochilmoqda…")
            DispatchQueue.main.asyncAfter(deadline: .now() + (silent ? 1.3 : 0.9)) {
                let open = Process()
                open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                open.arguments = ["-n", target.path]
                try? open.run()
                NSApp.terminate(nil)
            }
        } catch {
            try? FileManager.default.removeItem(at: tempStaged)
            if silent {
                print("SNOOPY_UPDATE: replace failed: \(error.localizedDescription)")
                fflush(stdout)
            } else {
                fail("Ilovani almashtirib boʻlmadi: \(error.localizedDescription)")
            }
        }
    }

    private func spawnRollbackHelper(marker: URL, backup: URL, target: URL) {
        func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let script = """
        #!/bin/sh
        sleep 10
        if [ ! -f \(q(marker.path)) ]; then
          if [ -d \(q(backup.path)) ]; then
            rm -rf \(q(target.path))
            mv \(q(backup.path)) \(q(target.path))
            /usr/bin/open -n \(q(target.path))
          fi
        fi
        rm -f \(q(marker.path))
        rm -f "$0"
        """
        let scriptURL = FileManager.default.temporaryDirectory.appendingPathComponent("snoopy-rollback-\(UUID().uuidString).sh")
        do {
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [scriptURL.path]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
        } catch {
            SnoopyLog.error("rollback helper failed: \(error.localizedDescription)")
        }
    }

    /// Called on app launch: if this build is the newly installed one, mark it healthy
    /// (write the marker) and remove the backup; if it is an older build (rollback happened), just clean up.
    func confirmHealthyLaunchIfNeeded() {
        guard let pending = UserDefaults.standard.dictionary(forKey: pendingUpdateKey) as? [String: String],
              let markerPath = pending["marker"], let backupPath = pending["backup"],
              let expected = pending["version"] else { return }
        let fm = FileManager.default
        if expected == currentVersion {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                try? Data("ok".utf8).write(to: URL(fileURLWithPath: markerPath), options: .atomic)
                try? fm.removeItem(atPath: backupPath)
                UserDefaults.standard.removeObject(forKey: self.pendingUpdateKey)
                SnoopyLog.info("update healthy: \(expected)")
            }
        } else {
            UserDefaults.standard.removeObject(forKey: pendingUpdateKey)
            if fm.fileExists(atPath: backupPath) { try? fm.removeItem(atPath: backupPath) }
        }
    }

    // MARK: - Rollback test hook

    /// Dev test: creates fake target/backup dirs and runs the rollback helper. If no marker is
    /// written within 10 s, the helper must restore the backup over the target.
    func runRollbackHelperTest() {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("SnoopyRollbackTest-\(UUID().uuidString)")
        let target = base.appendingPathComponent("Snoopy.app")
        let backup = base.appendingPathComponent("old.app")
        let marker = base.appendingPathComponent("healthy.ok")
        try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
        try? Data("new".utf8).write(to: target.appendingPathComponent("version.txt"))
        try? Data("old".utf8).write(to: backup.appendingPathComponent("version.txt"))
        spawnRollbackHelper(marker: marker, backup: backup, target: target)
        print("SNOOPY_ROLLBACK_TEST: target=\(target.path) backup=\(backup.path) marker=\(marker.path)")
        fflush(stdout)
    }

    // MARK: - Development / test mode

    /// SNOOPY_UPDATE_CHECK=1 prints the check result; SNOOPY_UPDATE_AUTO=1 installs immediately.
    func runEnvTestIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard env["SNOOPY_UPDATE_CHECK"] == "1" || env["SNOOPY_UPDATE_AUTO"] == "1" else { return }
        let auto = env["SNOOPY_UPDATE_AUTO"] == "1"
        URLSession.shared.dataTask(with: Self.latestRequest()) { [weak self] data, _, _ in
            guard let self else { return }
            guard let data, let release = Self.parseLatest(data) else {
                print("SNOOPY_UPDATE: parse failed")
                fflush(stdout)
                return
            }
            let newer = ReleaseInfo.isVersion(release.version, newerThan: self.currentVersion)
            print("SNOOPY_UPDATE: current=\(self.currentVersion) latest=\(release.version) newer=\(newer) zip=\(release.zipURL.lastPathComponent) channel=\(SettingsStore.shared.updateChannel.rawValue)")
            fflush(stdout)
            guard auto, newer else { return }
            DispatchQueue.main.async { self.install(release, silent: true) }
        }.resume()
    }
}
