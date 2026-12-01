import SwiftUI

// MARK: - Timer setup

/// The ruler sheet from the references: drag anywhere on the ticks to pick a
/// duration, then start it.
struct TimerSetupView: View {
    @ObservedObject var env: AppEnvironment
    @State private var minutes: Int = 15

    private var accent: Color { env.settings.accent.primary }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TimerRuler(minutes: $minutes, accent: accent)
                .frame(height: 66)
                .padding(.top, 6)

            HStack(alignment: .bottom, spacing: 12) {
                Button(action: start) {
                    Text("Start Timer")
                        .font(DS.label(13, .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(accent.opacity(0.16)))
                        .overlay(
                            Capsule().strokeBorder(accent.opacity(0.30), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)

                Spacer(minLength: 0)

                Text(display)
                    .font(.system(size: 46, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .contentTransition(.numericText())
            }
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var display: String {
        String(format: "%d:%02d", minutes, 0)
    }

    private func start() {
        env.timers.start(minutes: Double(minutes), label: minutes >= 60 ? "Hour" : "Timer")
        env.controller?.collapse()
    }
}

// MARK: - Ruler

struct TimerRuler: View {
    @Binding var minutes: Int
    var accent: Color
    var maximum: Int = 60

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 10
            let step = max((geo.size.width - inset * 2) / CGFloat(maximum), 1)

            ZStack(alignment: .topLeading) {
                ForEach(0...maximum, id: \.self) { minute in
                    tick(minute, step: step, inset: inset)
                }

                ForEach(Array(stride(from: 0, through: maximum, by: 5)), id: \.self) { minute in
                    Text("\(minute)")
                        .font(DS.mono(10, .medium))
                        .foregroundStyle(minute <= minutes ? accent.opacity(0.85) : accent.opacity(0.32))
                        .position(x: inset + CGFloat(minute) * step, y: 6)
                }

                Triangle()
                    .fill(accent)
                    .frame(width: 9, height: 6)
                    .position(x: inset + CGFloat(minutes) * step, y: 54)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        // Ignore the passive first event; only a real drag should move the marker.
                        guard abs(value.location.x - value.startLocation.x) >= 1 else { return }
                        let raw = (value.location.x - inset) / step
                        let picked = min(max(Int(raw.rounded()), 1), maximum)
                        if picked != minutes { minutes = picked }
                    }
            )
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .white, location: 0.02),
                        .init(color: .white, location: 0.97),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
    }

    private func tick(_ minute: Int, step: CGFloat, inset: CGFloat) -> some View {
        let isMajor = minute % 5 == 0
        let isOn = minute <= minutes
        return Rectangle()
            .fill(isOn ? accent.opacity(isMajor ? 0.95 : 0.70) : accent.opacity(0.26))
            .frame(width: isMajor ? 1.8 : 1, height: isMajor ? 22 : 14)
            .position(x: inset + CGFloat(minute) * step, y: isMajor ? 30 : 34)
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
