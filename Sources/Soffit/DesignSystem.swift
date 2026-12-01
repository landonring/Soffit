import SwiftUI
import AppKit
import CoreVideo

enum DS {
    static let primary = Color.white.opacity(0.94)
    static let secondary = Color.white.opacity(0.56)
    static let tertiary = Color.white.opacity(0.34)
    static let hairline = Color.white.opacity(0.09)
    static let chipFill = Color.white.opacity(0.06)
    static let chipFillStrong = Color.white.opacity(0.10)
    static let chipStroke = Color.white.opacity(0.08)

    static let radiusChip: CGFloat = 16
    static let island = Color.black
    static let islandHairline = Color.white.opacity(0.10)
    static let waveform = Color(red: 1.0, green: 0.63, blue: 0.12)

    static let cardWidth: CGFloat = 140
    static let tileWidth: CGFloat = 140
    /// Every widget is exactly this size.
    static let widgetWidth: CGFloat = 140
    static let chipHeight: CGFloat = 84
    static let chipGap: CGFloat = 6

    static func label(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

// MARK: - Notch shape

struct NotchShape: Shape, Animatable {
    var bottomRadius: CGFloat = 24
    var topRadius: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(bottomRadius, topRadius) }
        set {
            bottomRadius = newValue.first
            topRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let b = max(0, min(bottomRadius, min(rect.width / 2, rect.height)))
        let t = max(0, min(topRadius, min(rect.width / 2, rect.height)))

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + t))
        if t > 0 {
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + t, y: rect.minY),
                control: CGPoint(x: rect.minX, y: rect.minY)
            )
        }
        path.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY))
        if t > 0 {
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY + t),
                control: CGPoint(x: rect.maxX, y: rect.minY)
            )
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - b))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - b, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX + b, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - b),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - Glass (settings window chrome)

struct GlassBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
        view.state = .active
    }
}

enum TextureFactory {
    static let grain: NSImage = {
        let size = 128
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: size,
            pixelsHigh: size,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) ?? NSBitmapImageRep()

        guard let data = bitmap.bitmapData else { return NSImage() }
        var seed: UInt64 = 0x9E3779B97F4A7C15
        for y in 0..<size {
            for x in 0..<size {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let noise = UInt8((seed >> 33) & 0xFF)
                let index = (bitmap.bytesPerRow * y) + x * 4
                data[index] = noise
                data[index + 1] = noise
                data[index + 2] = noise
                data[index + 3] = noise > 150 ? 210 : 90
            }
        }
        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(bitmap)
        return image
    }()
}

struct GrainOverlay: View {
    var opacity: Double = 0.04

    var body: some View {
        Image(nsImage: TextureFactory.grain)
            .resizable(resizingMode: .tile)
            .opacity(opacity)
            .blendMode(.overlay)
            .allowsHitTesting(false)
    }
}

// MARK: - Surfaces

// MARK: - Small components

struct EqualizerBars: View {
    var isAnimating: Bool = true
    var barCount: Int = 3
    var color: Color = .white
    var size: CGFloat = 10

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24.0, paused: !isAnimating)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: size * 0.22) {
                ForEach(0..<barCount, id: \.self) { index in
                    let phase = t * 3.1 + Double(index) * 1.7
                    let height = isAnimating
                        ? (0.28 + 0.72 * abs(sin(phase) * cos(phase * 0.7 + Double(index))))
                        : 0.28
                    Capsule(style: .continuous)
                        .fill(color)
                        .frame(width: max(1.6, size * 0.2), height: size * height)
                }
            }
            .frame(width: size, height: size, alignment: .center)
        }
    }
}

/// The symmetric, glowing waveform Apple uses on the island.
struct WaveformBars: View {
    var isAnimating: Bool = true
    var tint: Color = DS.waveform
    var size: CGFloat = 16
    var barCount: Int = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20.0, paused: !isAnimating)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: max(1.6, size * 0.17)) {
                ForEach(0..<barCount, id: \.self) { index in
                    let center = Double(barCount - 1) / 2
                    let falloff = 1 - abs(Double(index) - center) / max(1, center)
                    let wobble = isAnimating
                        ? 0.55 + 0.45 * abs(sin(t * 2.1 + Double(index) * 0.85))
                        : 0.72
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint, tint.opacity(0.55)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(
                            width: max(1.8, size * 0.17),
                            height: size * (0.30 + 0.70 * falloff * wobble)
                        )
                }
            }
            .frame(width: size * 1.5, height: size)
        }
    }
}

struct MeterBar: View {
    var progress: Double
    var tint: Color = .white
    var height: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(tint.opacity(0.9))
                    .frame(width: max(0, min(1, progress)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

struct IconCircle: View {
    var symbol: String
    var tint: Color = .white
    var size: CGFloat = 26

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(
                Circle().fill(Color.white.opacity(0.07))
            )
    }
}

struct SoftButtonStyle: ButtonStyle {
    var tint: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint.opacity(configuration.isPressed ? 0.65 : 0.88))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    func hairlineDivider() -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(width: 1)
    }
}
