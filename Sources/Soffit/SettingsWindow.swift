import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?
    private var env: AppEnvironment?

    static var initialPane: SettingsPane = .widgets

    var windowNumber: Int? { window?.windowNumber }

    func show(env: AppEnvironment) {
        self.env = env
        env.permissions.refresh()
        env.shortcuts.refresh()

        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1060, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Soffit"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 940, height: 620)
        window.contentView = NSHostingView(rootView: SettingsRootView(env: env))
        window.setFrameAutosaveName("SoffitSettingsWindow")
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - Root

enum SettingsPane: String, CaseIterable, Identifiable {
    case widgets, appearance, behaviour, motion, permissions, presets, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .widgets: return "Widgets"
        case .appearance: return "Appearance"
        case .behaviour: return "Behaviour"
        case .motion: return "Motion"
        case .permissions: return "Permissions"
        case .presets: return "Presets"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .widgets: return "square.grid.2x2"
        case .appearance: return "paintpalette"
        case .behaviour: return "switch.2"
        case .motion: return "wind"
        case .permissions: return "lock.shield"
        case .presets: return "square.stack.3d.up"
        case .about: return "sparkles"
        }
    }
}

struct SettingsRootView: View {
    @ObservedObject var env: AppEnvironment
    @State private var pane: SettingsPane = SettingsWindowController.initialPane

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1)
            content
        }
        .frame(minWidth: 940, minHeight: 620)
        .background(
            ZStack {
                GlassBackground(material: .underWindowBackground)
                Color.black.opacity(0.55)
                RadialGradient(
                    colors: [env.store.settings.accent.primary.opacity(0.10), .clear],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: 700
                )
            }
            .ignoresSafeArea()
        )
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.black)
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(env.store.settings.accent.primary.opacity(0.45), lineWidth: 1)
                    Image(systemName: "capsule.portrait.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.8))
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 0) {
                    Text("Soffit")
                        .font(DS.label(13, .semibold))
                        .foregroundStyle(DS.primary)
                    Text("Dynamic Island for macOS")
                        .font(DS.label(9.5))
                        .foregroundStyle(DS.tertiary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 22)
            .padding(.bottom, 16)

            ForEach(SettingsPane.allCases) { item in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        pane = item
                    }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(width: 16)
                        Text(item.title)
                            .font(DS.label(12, .medium))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(pane == item ? DS.primary : DS.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(pane == item ? Color.white.opacity(0.09) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(pane == item ? Color.white.opacity(0.07) : .clear, lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Circle()
                    .fill(env.store.settings.accent.primary.opacity(0.7))
                    .frame(width: 5, height: 5)
                Text("⌥⌘N to open the notch")
                    .font(DS.label(9.5))
                    .foregroundStyle(DS.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .frame(width: 208)
        .frame(maxHeight: .infinity)
    }

    private var content: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                switch pane {
                case .widgets: WidgetsPane(env: env)
                case .appearance: AppearancePane(env: env)
                case .behaviour: BehaviourPane(env: env)
                case .motion: MotionPane(env: env)
                case .permissions: PermissionsPane(env: env)
                case .presets: PresetsPane(env: env)
                case .about: AboutPane(env: env)
                }
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 28)
            .padding(.top, 26)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(pane.title)
                .font(DS.label(24, .semibold))
                .foregroundStyle(DS.primary)
            Text(subtitle)
                .font(DS.label(11.5))
                .foregroundStyle(DS.secondary)
        }
        .padding(.bottom, 2)
    }

    private var subtitle: String {
        switch pane {
        case .widgets: return "Choose what lives on each side of the notch, and in it."
        case .appearance: return "Colour and shape. Everything previews live."
        case .behaviour: return "When the notch opens, where it appears, how it stays out of the way."
        case .motion: return "How liquid the opening feels."
        case .permissions: return "Soffit only asks for what a widget needs."
        case .presets: return "Save a look you like, or hand it to someone else."
        case .about: return "A notch that actually does something."
        }
    }
}

// MARK: - Building blocks

struct SettingsCard<Content: View>: View {
    var title: String?
    var footnote: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title.uppercased())
                    .font(DS.label(9.5, .bold))
                    .tracking(1.1)
                    .foregroundStyle(DS.tertiary)
            }
            content
            if let footnote {
                Text(footnote)
                    .font(DS.label(10))
                    .foregroundStyle(DS.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.035))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8)
                )
        )
    }
}

struct ToggleRow: View {
    var title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(DS.label(12, .medium))
                    .foregroundStyle(DS.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(DS.label(10.5))
                        .foregroundStyle(DS.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .tint(Color(hex: 0x6E8BFF))
        }
    }
}

struct SliderRow: View {
    var title: String
    var subtitle: String?
    @Binding var value: Double
    var range: ClosedRange<Double>
    var format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(DS.label(12, .medium))
                        .foregroundStyle(DS.primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(DS.label(10))
                            .foregroundStyle(DS.tertiary)
                    }
                }
                Spacer(minLength: 0)
                Text(format(value))
                    .font(DS.mono(10.5, .medium))
                    .foregroundStyle(DS.secondary)
            }
            Slider(value: $value, in: range)
                .controlSize(.small)
                .tint(Color(hex: 0x6E8BFF))
        }
    }
}

extension AppEnvironment {
    func bind<T>(_ keyPath: WritableKeyPath<NotchSettings, T>) -> Binding<T> {
        Binding(
            get: { self.store.settings[keyPath: keyPath] },
            set: { self.store.settings[keyPath: keyPath] = $0 }
        )
    }
}

// MARK: - Widgets pane

struct WidgetsPane: View {
    @ObservedObject var env: AppEnvironment
    @State private var addTarget: Side = .left

    enum Side: String, CaseIterable, Identifiable {
        case left = "Left"
        case middle = "Middle"
        case right = "Right"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Preview", footnote: nil) {
                NotchPreview(env: env)
                    .frame(maxWidth: .infinity)
                    .frame(height: 108)
            }

            HStack(alignment: .top, spacing: 14) {
                SlotColumn(env: env, side: .left)
                SlotColumn(env: env, side: .middle)
                SlotColumn(env: env, side: .right)
            }

            SettingsCard(title: "Library", footnote: "Drag a widget into a slot, or pick a slot and click. Up to three per side, one in the middle.") {
                Picker("", selection: $addTarget) {
                    ForEach(Side.allCases) { side in
                        Text("Add to \(side.rawValue)").tag(side)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 240)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 10)], spacing: 10) {
                    ForEach(WidgetKind.allPlaceable) { kind in
                        LibraryTile(kind: kind) {
                            add(kind, to: addTarget)
                        }
                        .opacity(isPlaced(kind) ? 0.55 : 1)
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private func isPlaced(_ kind: WidgetKind) -> Bool {
        env.store.settings.leftWidgets.contains(kind)
            || env.store.settings.rightWidgets.contains(kind)
            || env.store.settings.resolvedCenterWidgets.contains(kind)
    }

    private func add(_ kind: WidgetKind, to side: Side) {
        remove(kind)
        switch side {
        case .left:
            guard env.store.settings.leftWidgets.count < 3 else { return }
            var list = env.store.settings.leftWidgets
            list.append(kind)
            env.store.settings.leftWidgets = list
        case .middle:
            guard env.store.settings.resolvedCenterWidgets.isEmpty else { return }
            env.store.settings.centerWidgets = [kind]
        case .right:
            guard env.store.settings.rightWidgets.count < 3 else { return }
            var list = env.store.settings.rightWidgets
            list.append(kind)
            env.store.settings.rightWidgets = list
        }
    }

    private func remove(_ kind: WidgetKind) {
        env.store.settings.leftWidgets.removeAll { $0 == kind }
        env.store.settings.rightWidgets.removeAll { $0 == kind }
        env.store.settings.centerWidgets = env.store.settings.resolvedCenterWidgets.filter { $0 != kind }
    }
}

struct SlotColumn: View {
    @ObservedObject var env: AppEnvironment
    var side: WidgetsPane.Side
    @State private var targeted = false

    private var kinds: [WidgetKind] {
        switch side {
        case .left: return env.store.settings.leftWidgets
        case .middle: return env.store.settings.resolvedCenterWidgets
        case .right: return env.store.settings.rightWidgets
        }
    }

    private var title: String {
        switch side {
        case .left: return "Left of the notch"
        case .middle: return "In the notch"
        case .right: return "Right of the notch"
        }
    }

    var body: some View {
        SettingsCard(title: title, footnote: nil) {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 6) {
            if kinds.isEmpty {
                emptyState
            } else {
                ForEach(Array(kinds.enumerated()), id: \.element) { pair in
                    row(kind: pair.element, index: pair.offset)
                }
            }
        }
        .frame(minHeight: 150, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(targeted ? Color.white.opacity(0.03) : Color.clear)
        )
        .dropDestination(for: String.self) { items, _ in
            guard let dropped = items.first.flatMap({ WidgetKind(rawValue: $0) }) else { return false }
            insert(dropped, at: kinds.count)
            return true
        } isTargeted: { targeted = $0 }
    }

    private var emptyState: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus")
                .font(.system(size: 10, weight: .semibold))
            Text("Drop a widget here")
                .font(DS.label(10.5))
        }
        .foregroundStyle(DS.tertiary)
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    Color.white.opacity(targeted ? 0.28 : 0.10),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                )
        )
    }

    private func row(kind: WidgetKind, index: Int) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(DS.tertiary.opacity(0.7))
            Image(systemName: kind.symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(env.store.settings.accent.primary.opacity(0.9))
                .frame(width: 16)
            Text(kind.title)
                .font(DS.label(11.5, .medium))
                .foregroundStyle(DS.primary)
            Spacer(minLength: 0)
            Button {
                remove(kind)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(DS.tertiary)
                    .padding(4)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .draggable(kind.rawValue)
        .dropDestination(for: String.self) { items, _ in
            guard let dropped = items.first.flatMap({ WidgetKind(rawValue: $0) }) else { return false }
            insert(dropped, at: index)
            return true
        }
    }

    private func remove(_ kind: WidgetKind) {
        env.store.settings.leftWidgets.removeAll { $0 == kind }
        env.store.settings.rightWidgets.removeAll { $0 == kind }
        env.store.settings.centerWidgets = env.store.settings.resolvedCenterWidgets.filter { $0 != kind }
    }

    private func insert(_ kind: WidgetKind, at index: Int) {
        remove(kind)
        switch side {
        case .left:
            var list = env.store.settings.leftWidgets
            list.insert(kind, at: min(index, list.count))
            env.store.settings.leftWidgets = Array(list.prefix(3))
        case .middle:
            env.store.settings.centerWidgets = [kind]
        case .right:
            var list = env.store.settings.rightWidgets
            list.insert(kind, at: min(index, list.count))
            env.store.settings.rightWidgets = Array(list.prefix(3))
        }
    }
}

struct LibraryTile: View {
    var kind: WidgetKind
    var onAdd: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onAdd) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: kind.symbol)
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 0)
                    Image(systemName: "plus.circle")
                        .font(.system(size: 11, weight: .medium))
                        .opacity(hovering ? 0.9 : 0.35)
                }
                Text(kind.title)
                    .font(DS.label(11.5, .semibold))
                    .lineLimit(1)
                Text(kind.summary)
                    .font(DS.label(9.5))
                    .foregroundStyle(DS.tertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(DS.primary)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.075 : 0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.white.opacity(hovering ? 0.12 : 0.05), lineWidth: 0.8)
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .draggable(kind.rawValue) { EmptyView() }
    }
}

// MARK: - Preview

struct NotchPreview: View {
    @ObservedObject var env: AppEnvironment
    @State private var hovering = false

    private var scale: CGFloat { 0.62 }

    var body: some View {
        HStack(spacing: 0) {
            chips(env.store.settings.leftWidgets, alignTrailing: true)
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black)
                .frame(width: CGFloat(env.store.settings.notchWidth) * scale, height: 56)
                .overlay {
                    let center = env.store.settings.resolvedCenterWidgets
                    if center.isEmpty {
                        Text("notch")
                            .font(DS.label(7, .semibold))
                            .foregroundStyle(Color.white.opacity(0.18))
                            .padding(.bottom, 4)
                    } else {
                        HStack(spacing: 2) {
                            ForEach(center.prefix(2)) { kind in
                                WidgetChip(env: env, kind: kind)
                                    .scaleEffect(scale)
                                    .frame(width: kind.chipWidth * scale, height: DS.chipHeight * scale)
                            }
                        }
                    }
                }
            chips(env.store.settings.rightWidgets, alignTrailing: false)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: CGFloat(env.store.settings.cornerRadius) * 0.6, style: .continuous)
                    .fill(Color.black.opacity(0.35))
                RoundedRectangle(cornerRadius: CGFloat(env.store.settings.cornerRadius) * 0.6, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.09 * env.store.settings.borderGlow), .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                RoundedRectangle(cornerRadius: CGFloat(env.store.settings.cornerRadius) * 0.6, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.25), Color.white.opacity(0.04)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
                RadialGradient(
                    colors: [env.store.settings.accent.primary.opacity(0.20), .clear],
                    center: .top,
                    startRadius: 4,
                    endRadius: 280
                )
                .clipShape(RoundedRectangle(cornerRadius: CGFloat(env.store.settings.cornerRadius) * 0.6, style: .continuous))
            }
        )
        .frame(height: 78)
    }

    private func chips(_ kinds: [WidgetKind], alignTrailing: Bool) -> some View {
        HStack(spacing: 6) {
            if kinds.isEmpty {
                Text("Empty")
                    .font(DS.label(8, .medium))
                    .foregroundStyle(DS.tertiary)
                    .frame(width: 46, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                    )
            } else {
                ForEach(kinds.prefix(2)) { kind in
                    WidgetChip(env: env, kind: kind)
                        .scaleEffect(scale)
                        .frame(width: kind.chipWidth * scale, height: DS.chipHeight * scale)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(alignTrailing ? .trailing : .leading, 10)
    }
}

// MARK: - Appearance

struct AppearancePane: View {
    @ObservedObject var env: AppEnvironment

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Accent", footnote: "Used for the waveform, progress and highlights.") {
                HStack(spacing: 10) {
                    ForEach(AccentPreset.allCases) { preset in
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                env.store.settings.accent = preset
                            }
                        } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(preset.gradient)
                                    .frame(width: 30, height: 30)
                                    .overlay(
                                        Circle().strokeBorder(
                                            Color.white.opacity(env.store.settings.accent == preset ? 0.9 : 0.12),
                                            lineWidth: env.store.settings.accent == preset ? 1.6 : 0.8
                                        )
                                    )
                                    .shadow(color: preset.primary.opacity(0.35), radius: 8)
                                Text(preset.title)
                                    .font(DS.label(9, .medium))
                                    .foregroundStyle(env.store.settings.accent == preset ? DS.primary : DS.tertiary)
                            }
                            .frame(width: 54)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }

            SettingsCard(title: "Surface") {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Background")
                            .font(DS.label(12, .medium))
                            .foregroundStyle(DS.primary)
                        Text("Black stays solid; liquid glass lets the desktop show through")
                            .font(DS.label(10.5))
                            .foregroundStyle(DS.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Picker("", selection: Binding(
                        get: { env.store.settings.resolvedBackground },
                        set: { env.store.settings.background = $0 }
                    )) {
                        ForEach(NotchBackground.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 190)
                }
                if env.store.settings.resolvedBackground == .glass {
                    SliderRow(
                        title: "Glass",
                        subtitle: "Clear on the left, to see straight through; heavy frost on the right",
                        value: Binding(
                            get: { env.store.settings.resolvedGlassStrength },
                            set: { env.store.settings.glassStrength = $0 }
                        ),
                        range: 0...1,
                        format: { value in
                            value < 0.08 ? "Clear" : value > 0.92 ? "Frosted" : "\(Int(value * 100))%"
                        }
                    )
                }
                SliderRow(title: "Corner radius", subtitle: nil, value: env.bind(\.cornerRadius), range: 12...40, format: { "\(Int($0)) pt" })
                SliderRow(title: "Shadow", subtitle: nil, value: env.bind(\.shadowStrength), range: 0...1, format: { "\(Int($0 * 100))%" })
                SliderRow(title: "Edge glow", subtitle: nil, value: env.bind(\.borderGlow), range: 0...1, format: { "\(Int($0 * 100))%" })
                ToggleRow(title: "Film grain", subtitle: "A faint texture so the black never looks flat", isOn: env.bind(\.grainEnabled))
            }

            SettingsCard(title: "Shape", footnote: "Soffit measures the real notch when your Mac has one; these values are for Macs without.") {
                SliderRow(title: "Notch width", value: env.bind(\.notchWidth), range: 140...320, format: { "\(Int($0)) pt" })
                SliderRow(title: "Notch height", value: env.bind(\.notchHeight), range: 24...40, format: { "\(Int($0)) pt" })
                SliderRow(title: "Wings width", value: env.bind(\.expandedWidth), range: 780...1240, format: { "\(Int($0)) pt" })
                SliderRow(title: "Wings height", subtitle: "Minimum — the wings grow when widgets stack", value: env.bind(\.expandedHeight), range: 120...190, format: { "\(Int($0)) pt" })
                SliderRow(title: "Player width", value: env.bind(\.musicWidth), range: 820...1240, format: { "\(Int($0)) pt" })
                SliderRow(title: "Player height", value: env.bind(\.musicHeight), range: 230...340, format: { "\(Int($0)) pt" })
                ToggleRow(title: "Hang over the menu bar", subtitle: "Turn off to sit just below it", isOn: env.bind(\.overMenuBar))
            }
        }
    }
}

// MARK: - Behaviour

struct BehaviourPane: View {
    @ObservedObject var env: AppEnvironment
    @State private var keepAwakeMinutes: Int = KeepAwakeService.preferredMinutes

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Opening") {
                ToggleRow(title: "Open on hover", subtitle: "Slide the pointer to the notch", isOn: env.bind(\.expandOnHover))
                ToggleRow(title: "Open on click", subtitle: nil, isOn: env.bind(\.clickToExpand))
                ToggleRow(title: "Music focus on hover", subtitle: "When something is playing, the notch opens as the player", isOn: env.bind(\.musicFocusOnHover))
                SliderRow(title: "Close delay", subtitle: "How long it waits after the pointer leaves", value: env.bind(\.autoCollapseDelay), range: 0.05...1.2, format: { String(format: "%.2f s", $0) })
            }

            SettingsCard(title: "Placement") {
                ToggleRow(title: "Hide in full screen", subtitle: "Get out of the way of video and games", isOn: env.bind(\.hideInFullscreen))
                ToggleRow(title: "Launch at login", subtitle: nil, isOn: Binding(
                    get: { env.store.settings.launchAtLogin },
                    set: { newValue in
                        env.store.settings.launchAtLogin = newValue
                        LoginItem.setEnabled(newValue)
                    }
                ))
            }

            SettingsCard(title: "System") {
                ToggleRow(title: "Volume and brightness HUD", subtitle: "Show a compact readout inside the notch when you change either", isOn: env.bind(\.hudEnabled))
            }

            SettingsCard(
                title: "Keep awake",
                footnote: "Holds a power assertion so the Mac does not fall asleep on its own. The display can still turn off; quitting Soffit releases it."
            ) {
                ToggleRow(
                    title: "Keep my Mac awake",
                    subtitle: env.keepAwake.isActive ? keepAwakeStatus : "Also available in the menu bar and as a widget",
                    isOn: Binding(
                        get: { env.keepAwake.isActive },
                        set: { on in
                            if on {
                                env.keepAwake.activate(minutes: keepAwakeMinutes)
                            } else {
                                env.keepAwake.deactivate()
                            }
                        }
                    )
                )
                HStack(spacing: 10) {
                    Text("Turn off after")
                        .font(DS.label(11, .medium))
                        .foregroundStyle(DS.secondary)
                    Spacer(minLength: 0)
                    Menu {
                        ForEach(KeepAwakeService.presets, id: \.self) { minutes in
                            Button(KeepAwakeService.label(for: minutes)) { applyKeepAwake(minutes) }
                        }
                        Divider()
                        Button("Custom…") {
                            if let minutes = KeepAwakePrompt.ask(defaultMinutes: keepAwakeMinutes > 0 ? keepAwakeMinutes : 45) {
                                applyKeepAwake(minutes)
                            }
                        }
                        Button("Until I turn it off") { applyKeepAwake(0) }
                    } label: {
                        HStack(spacing: 5) {
                            Text(KeepAwakeService.label(for: keepAwakeMinutes))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 7, weight: .bold))
                                .foregroundStyle(DS.tertiary)
                        }
                        .font(DS.label(11, .semibold))
                        .foregroundStyle(DS.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.09)))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            }

            WeatherCityCard(env: env)
        }
    }

    private func applyKeepAwake(_ minutes: Int) {
        keepAwakeMinutes = minutes
        KeepAwakeService.setPreferredMinutes(minutes)
        if env.keepAwake.isActive {
            env.keepAwake.activate(minutes: minutes == 0 ? nil : minutes)
        }
    }

    private var keepAwakeStatus: String {
        if let endsAt = env.keepAwake.endsAt {
            let formatter = DateFormatter()
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            return "Awake until \(formatter.string(from: endsAt))"
        }
        return "Awake until you turn it off"
    }
}

// MARK: - Motion

struct WeatherCityCard: View {
    @ObservedObject var env: AppEnvironment
    @State private var city: String = UserDefaults.standard.string(forKey: "soffit.weatherCity") ?? ""

    var body: some View {
        SettingsCard(
            title: "Weather",
            footnote: "Soffit uses your current location by default. Type a city only if you want to pin the forecast somewhere else."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Button {
                        city = ""
                        env.weather.useCurrentLocation()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "location.fill")
                                .font(.system(size: 9, weight: .semibold))
                            Text("Use my current location")
                                .font(DS.label(11, .semibold))
                        }
                        .foregroundStyle(Color.black.opacity(0.85))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(Color.white.opacity(env.weather.usingCurrentLocation ? 0.92 : 0.55))
                        )
                    }
                    .buttonStyle(.plain)

                    Text(locationStatus)
                        .font(DS.label(10))
                        .foregroundStyle(DS.tertiary)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    Picker("", selection: env.bind(\.temperatureUnit)) {
                        ForEach(TemperatureUnit.allCases) { unit in
                            Text(unit.symbol).tag(unit)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 96)
                }

                HStack(spacing: 8) {
                    TextField("City", text: $city)
                        .textFieldStyle(.plain)
                        .font(DS.label(11.5))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                                )
                        )
                        .frame(width: 220)
                        .onSubmit { env.weather.setCity(city.trimmingCharacters(in: .whitespaces)) }

                    Button {
                        env.weather.setCity(city.trimmingCharacters(in: .whitespaces))
                    } label: {
                        Text("Use city")
                            .font(DS.label(11, .semibold))
                            .foregroundStyle(Color.black.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.9)))
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Text(env.weather.snapshot?.place ?? env.weather.status)
                        .font(DS.label(10.5))
                        .foregroundStyle(DS.tertiary)
                        .lineLimit(1)
                }
            }
            .onChange(of: env.store.settings.temperatureUnit) { _, _ in env.weather.refresh() }
        }
    }

    private var locationStatus: String {
        switch env.weather.authorizationStatus {
        case .authorized, .authorizedAlways:
            return env.weather.usingCurrentLocation ? "Using your location" : "Pinned to a city"
        case .denied, .restricted:
            return "Location is off in System Settings"
        default:
            return "Waiting for permission"
        }
    }
}

struct MotionPane: View {
    @ObservedObject var env: AppEnvironment

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Spring", footnote: "Lower response is faster; lower damping overshoots more.") {
                SliderRow(title: "Response", value: env.bind(\.springResponse), range: 0.15...0.8, format: { String(format: "%.2f s", $0) })
                SliderRow(title: "Damping", value: env.bind(\.springDamping), range: 0.45...1, format: { String(format: "%.2f", $0) })
                ToggleRow(title: "Always reduce motion", subtitle: "Ignore the spring completely", isOn: env.bind(\.reduceMotion))
            }

            SettingsCard(title: "Media") {
                ToggleRow(title: "Lyrics in the player", subtitle: "Synced from LRCLIB, highlighted line by line", isOn: env.bind(\.showLyrics))
                ToggleRow(title: "Visualiser", subtitle: nil, isOn: env.bind(\.showVisualizer))
            }
        }
    }
}

// MARK: - Permissions

struct PermissionsPane: View {
    @ObservedObject var env: AppEnvironment

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Access", footnote: "Allow sends a harmless \u{201C}what\u{2019}s playing\u{201D} event. macOS only lists Soffit under System Settings \u{203A} Automation after that first grant \u{2014} and only when Soffit was launched normally, not from a terminal.") {
                VStack(spacing: 8) {
                    ForEach(env.permissions.items) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.granted ? "checkmark.circle.fill" : "circle.dashed")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(item.granted ? Color.green.opacity(0.85) : DS.tertiary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(DS.label(11.5, .medium))
                                    .foregroundStyle(DS.primary)
                                Text(item.detail)
                                    .font(DS.label(9.5))
                                    .foregroundStyle(DS.tertiary)
                                if let hint = env.permissions.hint[item.id] {
                                    Text(hint)
                                        .font(DS.label(9))
                                        .foregroundStyle(Color.orange.opacity(0.92))
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                            if env.permissions.pending.contains(item.id) {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.6)
                                    .frame(width: 12, height: 12)
                                Text("Waiting\u{2026}")
                                    .font(DS.label(10))
                                    .foregroundStyle(DS.tertiary)
                            } else if !item.granted {
                                Button("Allow") {
                                    env.permissions.request(item)
                                }
                                .buttonStyle(.plain)
                                .font(DS.label(10, .semibold))
                                .foregroundStyle(DS.primary.opacity(0.9))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(Color.white.opacity(0.10)))

                                Button("Settings") {
                                    env.permissions.openSettings(for: item)
                                }
                                .buttonStyle(.plain)
                                .font(DS.label(10))
                                .foregroundStyle(DS.tertiary)
                                .help("Open the matching pane in System Settings")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            SettingsCard(title: "Request") {
                HStack(spacing: 8) {
                    PillButton(title: "Calendars", symbol: "calendar") { env.calendar.requestAccess() }
                    PillButton(title: "Reminders", symbol: "checklist") { env.reminders.requestAccess() }
                    PillButton(title: "Weather location", symbol: "location") { env.weather.refresh() }
                    Spacer(minLength: 0)
                    Button("Refresh") { env.permissions.refresh() }
                        .buttonStyle(.plain)
                        .font(DS.label(10, .medium))
                        .foregroundStyle(DS.tertiary)
                }
            }
        }
    }
}

// MARK: - Presets

struct PresetsPane: View {
    @ObservedObject var env: AppEnvironment
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Save this look") {
                HStack(spacing: 8) {
                    TextField("Preset name", text: $name)
                        .textFieldStyle(.plain)
                        .font(DS.label(11.5))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                                )
                        )
                        .frame(width: 220)

                    Button {
                        env.store.savePreset(named: name)
                        name = ""
                    } label: {
                        Text("Save preset")
                            .font(DS.label(11, .semibold))
                            .foregroundStyle(Color.black.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.9)))
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Button("Reset everything") {
                        env.store.resetToDefaults()
                    }
                    .buttonStyle(.plain)
                    .font(DS.label(10.5, .medium))
                    .foregroundStyle(DS.tertiary)
                }
            }

            SettingsCard(title: "Saved presets") {
                if env.store.presets.isEmpty {
                    Text("No presets yet. Dial in the look you like, then save it here.")
                        .font(DS.label(11))
                        .foregroundStyle(DS.tertiary)
                } else {
                    VStack(spacing: 6) {
                        ForEach(env.store.presets) { preset in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(preset.settings.accent.gradient)
                                    .frame(width: 16, height: 16)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.name)
                                        .font(DS.label(11.5, .medium))
                                        .foregroundStyle(DS.primary)
                                    Text("\(preset.settings.accent.title) · \(Int(preset.settings.notchWidth)) pt notch")
                                        .font(DS.label(9.5))
                                        .foregroundStyle(DS.tertiary)
                                }
                                Spacer(minLength: 0)
                                Button("Apply") { env.store.apply(preset) }
                                    .buttonStyle(.plain)
                                    .font(DS.label(10, .medium))
                                    .foregroundStyle(DS.secondary)
                                Button {
                                    env.store.delete(preset)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10))
                                        .foregroundStyle(DS.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.white.opacity(0.04))
                            )
                        }
                    }
                }
            }

            SettingsCard(title: "Share", footnote: "Presets export as plain JSON, so they move between Macs without an account.") {
                HStack(spacing: 8) {
                    PillButton(title: "Export", symbol: "square.and.arrow.up") { export() }
                    PillButton(title: "Import", symbol: "square.and.arrow.down") { importPresets() }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func export() {
        guard let data = env.store.exportPresets() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "soffit-presets.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url)
        }
    }

    private func importPresets() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            env.store.importPresets(from: data)
        }
    }
}

// MARK: - About

struct AboutPane: View {
    @ObservedObject var env: AppEnvironment

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: nil, footnote: nil) {
                HStack(alignment: .top, spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.black)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(env.store.settings.accent.primary.opacity(0.5), lineWidth: 1)
                            )
                        Image(systemName: "capsule.portrait.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                    .frame(width: 64, height: 64)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Soffit \(version)")
                            .font(DS.label(16, .semibold))
                            .foregroundStyle(DS.primary)
                        Text("A Dynamic Island for macOS, with 15 live widgets, Spotify and Apple Music playback, synced lyrics and audiobook controls.")
                            .font(DS.label(11))
                            .foregroundStyle(DS.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            SettingsCard(title: "Shortcuts") {
                ForEach([
                    ("⌥⌘N", "Open or close the notch"),
                    ("Hover", "Open the wings"),
                    ("Click the notch", "Open, or close"),
                    ("Drag files onto it", "Add them to the shelf")
                ], id: \.1) { shortcut, detail in
                    HStack {
                        Text(shortcut)
                            .font(DS.mono(10.5, .semibold))
                            .foregroundStyle(DS.primary)
                            .frame(width: 130, alignment: .leading)
                        Text(detail)
                            .font(DS.label(11))
                            .foregroundStyle(DS.secondary)
                        Spacer(minLength: 0)
                    }
                }
            }

            SettingsCard(title: "Privacy", footnote: nil) {
                Text("Everything stays on this Mac. Soffit writes settings, caches artwork and lyrics, and keeps notes in ~/Library/Application Support/Soffit. It talks to lrclib.net for lyrics and open-meteo.com for weather; nothing else leaves the machine.")
                    .font(DS.label(11))
                    .foregroundStyle(DS.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
