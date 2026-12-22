import AppKit

@main
enum SnoopyMain {
    static var delegate: AppDelegate?

    static func main() {
        if CLI.shouldRun(CommandLine.arguments) {
            exit(CLI.run(Array(CommandLine.arguments.dropFirst())))
        }
        let app = NSApplication.shared
        let d = AppDelegate()
        delegate = d
        app.delegate = d
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusBar = StatusBarController()
    private let onboarding = OnboardingController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBar.setup()
        AppState.shared.statusBar = statusBar
        AppState.shared.setup()
        AppState.shared.showOnboardingHandler = { [weak self] in
            self?.onboarding.show { UpdateChecker.shared.startPeriodicChecks() }
        }
        UpdateChecker.shared.confirmHealthyLaunchIfNeeded()

        let env = ProcessInfo.processInfo.environment
        if env["SNOOPY_UPDATE_CHECK"] == "1" || env["SNOOPY_UPDATE_AUTO"] == "1" {
            UpdateChecker.shared.runEnvTestIfRequested()
        } else if let path = env["SNOOPY_SELFTEST_AUDIO"] {
            AppState.shared.runSelfTest(path: path)
        } else if let path = env["SNOOPY_SELFTEST_FILE"] {
            AppState.shared.runFileSelfTest(path: path)
        } else if let seconds = env["SNOOPY_SELFTEST_RECORD"].flatMap(Double.init) {
            AppState.shared.runMicTest(seconds: seconds)
        } else if env["SNOOPY_SMOKE"] == "1" {
            runSmoke()
        } else if env["SNOOPY_ROLLBACK_TEST"] == "1" {
            UpdateChecker.shared.runRollbackHelperTest()
        } else if let tab = env["SNOOPY_OPEN_WINDOW"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                switch tab {
                case "history": AppState.shared.showHistory()
                case "diagnostics": AppState.shared.showDiagnostics()
                case "popover": self.statusBar.showPopoverForTest()
                default: AppState.shared.showSettings()
                }
            }
        } else if env["SNOOPY_LOGIN_TEST"] == "1" {
            do {
                try LaunchAtLogin.set(true)
                print("SNOOPY_LOGIN: enabled=\(LaunchAtLogin.isEnabled)")
                try LaunchAtLogin.set(false)
                print("SNOOPY_LOGIN: disabled=\(LaunchAtLogin.isEnabled)")
            } catch {
                print("SNOOPY_LOGIN: error=\(error)")
            }
            fflush(stdout)
        } else if !SettingsStore.shared.didOnboard {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.onboarding.show {
                    UpdateChecker.shared.startPeriodicChecks()
                }
            }
        } else {
            UpdateChecker.shared.startPeriodicChecks()
        }
    }

    /// Files dropped onto the app icon / opened with Snoopy → transcribe.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where !url.hasDirectoryPath {
            AppState.shared.transcribeFile(url: url)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        TranscriptStore.shared.flush()
    }

    private func runSmoke() {
        AppState.shared.showSettings()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { AppState.shared.showHistory() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { AppState.shared.showDiagnostics() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            print("SNOOPY_SMOKE_OK")
            fflush(stdout)
            NSApp.terminate(nil)
        }
    }
}
