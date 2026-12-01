import AppKit

var retainedDelegate: AnyObject?

MainActor.assumeIsolated {
    let application = NSApplication.shared
    application.setActivationPolicy(.accessory)

    let delegate = AppDelegate()
    retainedDelegate = delegate
    application.delegate = delegate

    application.run()
}
