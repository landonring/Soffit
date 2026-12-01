import SwiftUI
import AppKit

// MARK: - Collapsed

struct CollapsedContent: View {
    @ObservedObject var env: AppEnvironment

    var body: some View {
        HStack(spacing: 8) {
            if let artwork = env.media.artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6)
                    )
            } else {
                Circle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 4, height: 4)
            }

            Spacer(minLength: 0)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(context.date, format: .dateTime.hour().minute())
                    .font(DS.mono(10.5, .semibold))
                    .foregroundStyle(Color.white.opacity(0.40))
            }

            if let timer = env.timers.timers.first {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(timer.remaining.clockString)
                        .font(DS.mono(10.5, .semibold))
                        .foregroundStyle(DS.waveform)
                }
            }

            if env.media.isPlaying {
                WaveformBars(isAnimating: true, tint: DS.waveform, size: 13)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 9)
        .frame(maxHeight: .infinity)
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.2), value: env.media.isPlaying)
    }
}

// MARK: - Wings

struct WingsContent: View {
    @ObservedObject var env: AppEnvironment

    var body: some View {
        let settings = env.settings

        GeometryReader { geo in
            let plan = WingLayout.plan(
                width: geo.size.width,
                settings: settings,
                notch: env.ui.metrics.notchWidth
            )
            HStack(spacing: 0) {
                WingCluster(env: env, kinds: settings.leftWidgets, perRow: plan.perRow)
                CenterCluster(env: env, kinds: settings.resolvedCenterWidgets)
                    .frame(width: plan.centerSlot)
                WingCluster(env: env, kinds: settings.rightWidgets, perRow: plan.perRow)
            }
            .padding(.horizontal, WingLayout.outer)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// Where the chips land for a given panel width. Used by the window sizing and
/// by the wings themselves, so the two never disagree.
enum WingLayout {
    static let gap: CGFloat = 8
    static let rowGap: CGFloat = 8
    static let outer: CGFloat = 14
    /// Breathing room above and below the stack.
    static let verticalPadding: CGFloat = 48

    struct Plan {
        var centerSlot: CGFloat
        var perRow: Int
        var height: CGFloat
        var rows: Int
    }

    static func centerSlot(kinds: [WidgetKind], notch: CGFloat) -> CGFloat {
        let visible = Array(kinds.prefix(2))
        guard !visible.isEmpty else { return max(notch, 120) }
        let width = visible.reduce(CGFloat(0)) { $0 + $1.chipWidth }
            + CGFloat(visible.count - 1) * gap
        return max(notch, width + 20)
    }

    static func perRow(sideSpace: CGFloat) -> Int {
        max(1, Int(((sideSpace + gap) / (DS.widgetWidth + gap)).rounded(.down)))
    }

    static func rows(count: Int, perRow: Int) -> Int {
        max(1, Int((Double(min(count, 3)) / Double(max(perRow, 1))).rounded(.up)))
    }

    static func height(rows: Int) -> CGFloat {
        CGFloat(rows) * DS.chipHeight + CGFloat(max(0, rows - 1)) * rowGap + verticalPadding
    }

    static func plan(width: CGFloat, settings: NotchSettings, notch: CGFloat) -> Plan {
        let center = centerSlot(kinds: settings.resolvedCenterWidgets, notch: notch)
        let sideSpace = max(DS.widgetWidth, (width - outer * 2 - center - 16) / 2)
        let columns = perRow(sideSpace: sideSpace)
        let rows = max(
            self.rows(count: settings.leftWidgets.count, perRow: columns),
            self.rows(count: settings.rightWidgets.count, perRow: columns)
        )
        return Plan(centerSlot: center, perRow: columns, height: height(rows: rows), rows: rows)
    }
}

/// The island itself: one widget (or a short row) sitting in the notch.
struct CenterCluster: View {
    @ObservedObject var env: AppEnvironment
    var kinds: [WidgetKind]

    var body: some View {
        HStack(spacing: WingLayout.gap) {
            ForEach(Array(kinds.prefix(2).enumerated()), id: \.element) { index, kind in
                if index > 0 {
                    Rectangle()
                        .fill(DS.islandHairline)
                        .frame(width: 1, height: 34)
                }
                WidgetChip(env: env, kind: kind)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

struct WingCluster: View {
    @ObservedObject var env: AppEnvironment
    var kinds: [WidgetKind]
    var perRow: Int

    private var visible: [WidgetKind] { Array(kinds.prefix(3)) }

    private var rows: [[WidgetKind]] {
        guard !visible.isEmpty else { return [] }
        let size = max(perRow, 1)
        return stride(from: 0, to: visible.count, by: size).map { start in
            Array(visible[start..<min(start + size, visible.count)])
        }
    }

    var body: some View {
        VStack(spacing: WingLayout.rowGap) {
            if visible.isEmpty {
                EmptyWingHint()
            } else {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: WingLayout.gap) {
                        ForEach(Array(row.enumerated()), id: \.element) { index, kind in
                            if index > 0 {
                                Rectangle()
                                    .fill(DS.islandHairline)
                                    .frame(width: 1, height: 34)
                            }
                            WidgetChip(env: env, kind: kind)
                                .transition(
                                    .asymmetric(
                                        insertion: .scale(scale: 0.88)
                                            .combined(with: .opacity),
                                        removal: .opacity
                                    )
                                )
                                .animation(
                                    .spring(response: 0.32, dampingFraction: 0.78),
                                    value: env.ui.mode
                                )
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

struct EmptyWingHint: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 12, weight: .medium))
            Text("Add widgets")
                .font(DS.label(12, .medium))
        }
        .foregroundStyle(DS.tertiary)
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        )
    }
}

// MARK: - HUD

struct HUDOverlay: View {
    var payload: HUDPayload
    var accent: AccentPreset

    private var symbol: String {
        switch payload.kind {
        case .volume: return payload.value <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill"
        case .mute: return "speaker.slash.fill"
        case .brightness: return "sun.max.fill"
        }
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.8))
                .frame(width: 16)
            MeterBar(progress: payload.value, tint: accent.primary, height: 4)
                .frame(width: 108)
            Text("\(Int((payload.value * 100).rounded()))")
                .font(DS.mono(10.5, .semibold))
                .foregroundStyle(Color.white.opacity(0.55))
                .frame(width: 22, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.72))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
        )
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}
