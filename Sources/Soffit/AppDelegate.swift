import AppKit

extension Notification.Name {
    static let soffitOpenSettings = Notification.Name("SoffitOpenSettings")
    static let soffitToggleNotch = Notification.Name("SoffitToggleNotch")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SettingsStore()
    private var env: AppEnvironment!
    private var controller: NotchController!
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        env = AppEnvironment(store: store)
        controller = NotchController(env: env)
        statusItem = StatusItemController(env: env)

        NotificationCenter.default.addObserver(
            forName: .soffitToggleNotch,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.controller.toggle() }
        }

        if DebugSnapshot.isRequested {
            if ProcessInfo.processInfo.environment["SOFFIT_DEMO"] == nil {
                setenv("SOFFIT_NO_MEDIA", "1", 1)
            }
            if let raw = ProcessInfo.processInfo.environment["SOFFIT_SNAPSHOT_PANE"],
               let pane = SettingsPane(rawValue: raw) {
                SettingsWindowController.initialPane = pane
            }
            if ProcessInfo.processInfo.environment["SOFFIT_DEMO"] != nil {
                self.env.media.start()
            }
            let mode = ProcessInfo.processInfo.environment["SOFFIT_SNAPSHOT_MODE"] ?? "collapsed"
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 900_000_000)
                var settingsWindow: Bool { mode == "settings" }
                switch mode {
                case "wings": self.controller.expand(mode: .wings, reason: .click)
                case "music": self.controller.expand(mode: .music, reason: .click)
                case "shelf": self.controller.expand(mode: .shelf, reason: .click)
                case "timer": self.controller.expand(mode: .timer, reason: .click)
                case "settings": self.openSettings()
                default: break
                }
                try? await Task.sleep(nanoseconds: 2_800_000_000)
                if settingsWindow {
                    let pane = ProcessInfo.processInfo.environment["SOFFIT_SNAPSHOT_PANE"] ?? "widgets"
                    if let number = SettingsWindowController.shared.windowNumber, number != 0 {
                        _ = DebugSnapshot.captureWindow(number: number, named: "notch-\(mode)-\(pane)")
                    }
                } else {
                    self.controller.snapshot(named: "notch-\(mode)")
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
                NSApp.terminate(nil)
            }
        }

        NotificationCenter.default.addObserver(
            forName: .soffitOpenSettings,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.openSettings() }
        }
    }

    private func openSettings() {
        SettingsWindowController.shared.show(env: env)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
