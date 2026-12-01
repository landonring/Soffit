import AppKit
import SwiftUI

struct NotchMetrics: Equatable {
    var screenFrame: NSRect = .zero
    var visibleFrame: NSRect = .zero
    var menuBarHeight: CGFloat = 24
    var notchWidth: CGFloat = 210
    var notchHeight: CGFloat = 32
    var hasHardwareNotch: Bool = false
    var scale: CGFloat = 2

    static func current(settings: NotchSettings) -> NotchMetrics {
        let screen = NSScreen.main ?? NSScreen.screens.first
        return metrics(for: screen, settings: settings)
    }

    static func metrics(for screen: NSScreen?, settings: NotchSettings) -> NotchMetrics {
        guard let screen else { return NotchMetrics() }

        let frame = screen.frame
        let visible = screen.visibleFrame
        let menuBar = max(0, frame.maxY - visible.maxY)

        var hardwareWidth: CGFloat = 0
        var hardwareHeight: CGFloat = 0
        var hasNotch = false

        let safeTop = screen.safeAreaInsets.top
        if safeTop > 0 {
            hasNotch = true
            hardwareHeight = safeTop
            let left = screen.auxiliaryTopLeftArea ?? .zero
            let right = screen.auxiliaryTopRightArea ?? .zero
            if left.width > 1, right.width > 1 {
                hardwareWidth = frame.width - left.width - right.width
            }
        }

        return NotchMetrics(
            screenFrame: frame,
            visibleFrame: visible,
            menuBarHeight: menuBar,
            notchWidth: hasNotch ? max(hardwareWidth, 120) : CGFloat(settings.notchWidth),
            notchHeight: hasNotch ? max(hardwareHeight, 24) : CGFloat(settings.notchHeight),
            hasHardwareNotch: hasNotch,
            scale: screen.backingScaleFactor
        )
    }
}

extension NSScreen {
    var isBuiltIn: Bool {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return false
        }
        return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
    }
}
