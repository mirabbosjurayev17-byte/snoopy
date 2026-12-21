import AppKit
import Foundation
import Security

/// In-app updater backed by GitHub Releases.
/// Downloads `Snoopy.zip`, verifies that the new bundle is signed by the same certificate as the
/// running app, swaps the bundle and relaunches. Downloads made with URLSession are not
/// quarantined by Gatekeeper, so self-signed updates install without any system warnings.
final class UpdateChecker {
    static let shared = UpdateChecker()
    static let repo = "mirabbosjurayev17-byte/snoopy"
    private let lastCheckKey = "lastUpdateCheck"

    struct Release {
        let version: String
        let zipURL: URL
        let htmlURL: URL
        let notes: String
    }

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }

    // MARK: - Check

    func checkAutomaticallyIfDue() {
        let last = UserDefaults.standard.double(forKey: lastCheckKey)
        if Date().timeIntervalSince1970 - last < 24 * 3600 { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.check(manual: false)
        }
    }

    func check(manual: Bool) {
        if manual { AppState.shared.hud.showHint("Yangilanish tekshirilmoqda…") }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(UpdateChecker.repo)/releases/latest")!)
        request.setValue("Snoopy/\(currentVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let self else { return }
            guard let data, let release = Self.parseRelease(data) else {
                if manual {
                    DispatchQueue.main.async {
                        Self.showMessage(title: "Tekshirib boʻlmadi", text: "Internet aloqasini tekshiring yoki keyinroq urinib koʻring.")
                    }
                }
                return
            }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: self.lastCheckKey)
            let newer = Self.isVersion(release.version, newerThan: self.currentVersion)
            DispatchQueue.main.async {
                if newer {
                    self.offerUpdate(release)
                } else if manual {
                    Self.showMessage(title: "Snoopy yangilangan", text: "Hozirgi versiya: \(self.currentVersion). Yangiroq versiya yoʻq.")
                }
            }
        }.resume()
    }

    // MARK: - Parsing / version

    static func parseRelease(_ data: Data) -> Release? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String,
              let html = obj["html_url"] as? String, let htmlURL = URL(string: html),
              let assets = obj["assets"] as? [[String: Any]] else { return nil }
        let version = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        var zipURL: URL?
        for asset in assets {
            guard let name = asset["name"] as? String,
                  let urlString = asset["browser_download_url"] as? String,
                  let url = URL(string: urlString) else { continue }
            if name == "Snoopy.zip" || (name.hasPrefix("Snoopy-") && name.hasSuffix(".zip")) {
                zipURL = url
                break
            }
        }
        guard let zipURL else { return nil }
        return Release(version: version, zipURL: zipURL, htmlURL: htmlURL, notes: obj["body"] as? String ?? "")
    }

    static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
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
            install(release)
        } else if response == .alertThirdButtonReturn {
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    // MARK: - Install

    func install(_ release: Release) {
        AppState.shared.hud.showHint("Yuklanmoqda…")
        var request = URLRequest(url: release.zipURL)
        request.setValue("Snoopy/\(currentVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 120
        URLSession.shared.downloadTask(with: request) { [weak self] tmp, _, error in
            guard let self else { return }
            guard let tmp, error == nil else {
                DispatchQueue.main.async { self.fail("Yuklab boʻlmadi. Internet aloqasini tekshiring.") }
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let staged = try Self.prepareUpdate(zipURL: tmp)
                    DispatchQueue.main.async { self.applyUpdate(staged: staged) }
                } catch {
                    DispatchQueue.main.async { self.fail("Yangilanishni tekshirib boʻlmadi: \(error.localizedDescription)") }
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

    private func applyUpdate(staged: URL) {
        let target = Bundle.main.bundleURL
        let parent = target.deletingLastPathComponent()
        let tempStaged = parent.appendingPathComponent(".SnoopyUpdate-\(UUID().uuidString).app")
        let backup = parent.appendingPathComponent(".SnoopyOld-\(UUID().uuidString).app")
        do {
            try FileManager.default.copyItem(at: staged, to: tempStaged)
            try FileManager.default.moveItem(at: target, to: backup)
            do {
                try FileManager.default.moveItem(at: tempStaged, to: target)
            } catch {
                try? FileManager.default.moveItem(at: backup, to: target)
                throw error
            }
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
            AppState.shared.hud.showHint("Yangilanish oʻrnatildi — qayta ochilmoqda…")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                let open = Process()
                open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                open.arguments = ["-n", target.path]
                try? open.run()
                NSApp.terminate(nil)
            }
        } catch {
            try? FileManager.default.removeItem(at: tempStaged)
            fail("Ilovani almashtirib boʻlmadi: \(error.localizedDescription)")
        }
    }

    // MARK: - Development / test mode

    /// SNOOPY_UPDATE_CHECK=1 prints the check result; SNOOPY_UPDATE_AUTO=1 installs immediately.
    func runEnvTestIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard env["SNOOPY_UPDATE_CHECK"] == "1" || env["SNOOPY_UPDATE_AUTO"] == "1" else { return }
        let auto = env["SNOOPY_UPDATE_AUTO"] == "1"
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(UpdateChecker.repo)/releases/latest")!)
        request.setValue("Snoopy/\(currentVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let self else { return }
            guard let data, let release = Self.parseRelease(data) else {
                print("SNOOPY_UPDATE: parse failed")
                fflush(stdout)
                return
            }
            let newer = Self.isVersion(release.version, newerThan: self.currentVersion)
            print("SNOOPY_UPDATE: current=\(self.currentVersion) latest=\(release.version) newer=\(newer) zip=\(release.zipURL.lastPathComponent)")
            fflush(stdout)
            guard auto, newer else { return }
            var download = URLRequest(url: release.zipURL)
            download.setValue("Snoopy/\(self.currentVersion) (macOS)", forHTTPHeaderField: "User-Agent")
            URLSession.shared.downloadTask(with: download) { tmp, _, _ in
                guard let tmp else {
                    print("SNOOPY_UPDATE: download failed")
                    fflush(stdout)
                    return
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let staged = try Self.prepareUpdate(zipURL: tmp)
                        print("SNOOPY_UPDATE: verified \(staged.path)")
                        fflush(stdout)
                        DispatchQueue.main.async { self.applyUpdate(staged: staged) }
                    } catch {
                        print("SNOOPY_UPDATE: prepare failed: \(error.localizedDescription)")
                        fflush(stdout)
                    }
                }
            }.resume()
        }.resume()
    }
}
