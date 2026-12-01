import AppKit
import ServiceManagement
import Combine

@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let env: AppEnvironment
    private var keepAwakeItem: NSMenuItem?
    private var keepAwakeMenu: NSMenu?
    private var cancellables: Set<AnyCancellable> = []

    init(env: AppEnvironment) {
        self.env = env
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configure()
    }

    private func configure() {
        if let button = statusItem.button {
            let image = NSImage(
                systemSymbolName: "capsule.portrait.fill",
                accessibilityDescription: "Soffit"
            )
            image?.isTemplate = true
            button.image = image
            button.image?.size = NSSize(width: 18, height: 13)
        }

        let menu = NSMenu()

        let openItem = NSMenuItem(title: "Open Soffit", action: #selector(openNotch), keyEquivalent: "n")
        openItem.target = self
        openItem.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(openItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let keepAwakeRoot = NSMenuItem(title: "Keep Awake", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.addItem(makeKeepAwakeItem("Off", tag: 0, action: #selector(setKeepAwake(_:))))
        for minutes in KeepAwakeService.presets {
            submenu.addItem(makeKeepAwakeItem("\(minutes) Minutes", tag: minutes, action: #selector(setKeepAwake(_:))))
        }
        submenu.addItem(makeKeepAwakeItem("Custom…", tag: -2, action: #selector(customKeepAwake)))
        submenu.addItem(.separator())
        submenu.addItem(makeKeepAwakeItem("Until Turned Off", tag: -1, action: #selector(setKeepAwake(_:))))
        keepAwakeRoot.submenu = submenu
        self.keepAwakeItem = keepAwakeRoot
        self.keepAwakeMenu = submenu
        menu.addItem(keepAwakeRoot)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LoginItem.isEnabled ? .on : .off
        loginItem.tag = 100
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Soffit", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
        statusItem.menu = menu
        refreshKeepAwake()
    }

    private func makeKeepAwakeItem(_ title: String, tag: Int, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.tag = tag
        return item
    }

    @objc private func customKeepAwake() {
        // The menu is still closing; ask once it is gone.
        DispatchQueue.main.async { [weak self] in
            guard let self, let minutes = KeepAwakePrompt.ask() else { return }
            KeepAwakeService.setPreferredMinutes(minutes)
            self.env.keepAwake.activate(minutes: minutes)
            self.refreshKeepAwake()
        }
    }

    @objc private func setKeepAwake(_ sender: NSMenuItem) {
        switch sender.tag {
        case 0:
            env.keepAwake.deactivate()
        case -1:
            env.keepAwake.activate(minutes: nil)
        default:
            env.keepAwake.activate(minutes: sender.tag)
        }
        refreshKeepAwake()
    }

    private func refreshKeepAwake() {
        guard let keepAwakeMenu, let keepAwakeItem else { return }
        let active = env.keepAwake.isActive
        keepAwakeItem.state = active ? .on : .off
        if active, let endsAt = env.keepAwake.endsAt {
            let formatter = DateFormatter()
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            keepAwakeItem.title = "Keep Awake (until \(formatter.string(from: endsAt)))"
        } else {
            keepAwakeItem.title = active ? "Keep Awake (on)" : "Keep Awake"
        }
        for item in keepAwakeMenu.items {
            let on: Bool
            if !active {
                on = item.tag == 0
            } else if let minutes = env.keepAwake.activeMinutes {
                if item.tag == -2 {
                    on = !KeepAwakeService.presets.contains(minutes)
                } else {
                    on = item.tag == minutes
                }
            } else {
                on = item.tag == -1
            }
            item.state = on ? .on : .off
        }
    }

    @objc private func openNotch() {
        env.controller?.expand(mode: .wings, reason: .click)
    }

    @objc private func openSettings() {
        NotificationCenter.default.post(name: .soffitOpenSettings, object: nil)
    }

    @objc private func toggleLogin() {
        let enabled = !LoginItem.isEnabled
        LoginItem.setEnabled(enabled)
        env.store.settings.launchAtLogin = enabled
        statusItem.menu?.item(withTag: 100)?.state = enabled ? .on : .off
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

extension StatusItemController: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        refreshKeepAwake()
    }
}

enum LoginItem {
    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    static func setEnabled(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSLog("Soffit: login item change failed — \(error.localizedDescription)")
            }
        }
    }
}
