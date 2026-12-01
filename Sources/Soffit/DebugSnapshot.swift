import AppKit
import SwiftUI

@MainActor
enum DebugSnapshot {
    static var isRequested: Bool {
        ProcessInfo.processInfo.environment["SOFFIT_SNAPSHOT"] != nil
    }

    static var directory: String {
        ProcessInfo.processInfo.environment["SOFFIT_SNAPSHOT"] ?? NSTemporaryDirectory()
    }

    static func captureWindow(number: Int, named name: String) -> Bool {
        guard let image = CGWindowListCreateImage(
            .null,
            .optionIncludingWindow,
            CGWindowID(number),
            [.boundsIgnoreFraming, .bestResolution]
        ) else {
            return false
        }
        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        let url = URL(fileURLWithPath: directory).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(
            at: URL(fileURLWithPath: directory),
            withIntermediateDirectories: true
        )
        do {
            try data.write(to: url)
            NSLog("Soffit: snapshot wrote \(url.path) \(rep.pixelsWide)x\(rep.pixelsHigh)")
            return true
        } catch {
            NSLog("Soffit: snapshot failed \(error.localizedDescription)")
            return false
        }
    }

    /// Renders a SwiftUI view offscreen, with a warm backdrop so glass reads on its own.
    static func render<V: View>(_ view: V, size: CGSize, scale: CGFloat = 2, named name: String) {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = scale
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else { return }
        let url = URL(fileURLWithPath: directory).appendingPathComponent("\(name).png")
        try? FileManager.default.createDirectory(
            at: URL(fileURLWithPath: directory),
            withIntermediateDirectories: true
        )
        try? data.write(to: url)
        NSLog("Soffit: render wrote \(url.path)")
    }
}
