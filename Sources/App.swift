import AppKit

@main
enum SnoopyMain {
    static var delegate: AppDelegate?

    static func main() {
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBar.setup()
        AppState.shared.statusBar = statusBar
        AppState.shared.setup()

        let env = ProcessInfo.processInfo.environment
        if env["SNOOPY_UPDATE_CHECK"] == "1" || env["SNOOPY_UPDATE_AUTO"] == "1" {
            UpdateChecker.shared.runEnvTestIfRequested()
        } else if let path = env["SNOOPY_SELFTEST_AUDIO"] {
            AppState.shared.runSelfTest(path: path)
        } else if let seconds = env["SNOOPY_SELFTEST_RECORD"].flatMap(Double.init) {
            AppState.shared.runMicTest(seconds: seconds)
        } else if !SettingsStore.shared.didOnboard {
            SettingsStore.shared.didOnboard = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                AppState.shared.showSettings()
            }
        } else {
            UpdateChecker.shared.checkAutomaticallyIfDue()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        TranscriptStore.shared.flush()
    }
}
