import SwiftUI
import Foundation

// MARK: - Widgets

enum ChipSize {
    case tile
    case card
}

enum WidgetKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case clock
    case calendar
    case reminders
    case weather
    case battery
    case systemStats
    case music
    case audiobook
    case timer
    case clipboard
    case notes
    case focus
    case shortcuts
    case visualizer
    case keepAwake

    var id: String { rawValue }

    /// All widgets share one footprint so a wing always looks like a grid.
    var chipWidth: CGFloat { DS.widgetWidth }

    var title: String {
        switch self {
        case .clock: return "Clock"
        case .calendar: return "Calendar"
        case .reminders: return "Reminders"
        case .weather: return "Weather"
        case .battery: return "Battery"
        case .systemStats: return "System"
        case .music: return "Now Playing"
        case .audiobook: return "Audiobook"
        case .timer: return "Timers"
        case .clipboard: return "Clipboard"
        case .notes: return "Quick Note"
        case .focus: return "Focus"
        case .shortcuts: return "Shortcuts"
        case .visualizer: return "Visualiser"
        case .keepAwake: return "Keep Awake"
        }
    }

    var summary: String {
        switch self {
        case .clock: return "Time, date and world clocks"
        case .calendar: return "Today's events and what's next"
        case .reminders: return "Due reminders you can tick off"
        case .weather: return "Current conditions and the next hours"
        case .battery: return "Charge, health and time remaining"
        case .systemStats: return "CPU, memory and network"
        case .music: return "Spotify or Apple Music, with artwork"
        case .audiobook: return "Apple Books audiobooks and progress"
        case .timer: return "Concurrent timers and a stopwatch"
        case .clipboard: return "Recent copies, pinned and searchable"
        case .notes: return "A scratchpad that stays put"
        case .focus: return "Focus status and one-tap switch"
        case .shortcuts: return "Run your pinned Shortcuts"
        case .visualizer: return "A live bar visualiser for what's playing"
        case .keepAwake: return "Stop the Mac from sleeping"
        }
    }

    var symbol: String {
        switch self {
        case .clock: return "clock"
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .weather: return "cloud.sun.fill"
        case .battery: return "battery.75percent"
        case .systemStats: return "cpu"
        case .music: return "music.note"
        case .audiobook: return "book.pages.fill"
        case .timer: return "timer"
        case .clipboard: return "doc.on.clipboard.fill"
        case .notes: return "scribble.variable"
        case .focus: return "moon.fill"
        case .shortcuts: return "bolt.fill"
        case .visualizer: return "waveform"
        case .keepAwake: return "cup.and.saucer.fill"
        }
    }

    var size: ChipSize {
        switch self {
        case .clock, .calendar, .weather, .reminders, .music, .audiobook, .notes, .clipboard, .keepAwake:
            return .card
        case .battery, .systemStats, .timer, .focus, .shortcuts, .visualizer:
            return .tile
        }
    }

    /// Widgets that make sense to place in a wing slot.
    static var allPlaceable: [WidgetKind] { allCases }
}

// MARK: - Appearance

enum AccentPreset: String, Codable, CaseIterable, Identifiable {
    case aurora
    case sunset
    case mint
    case lilac
    case ice
    case graphite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .aurora: return "Aurora"
        case .sunset: return "Sunset"
        case .mint: return "Mint"
        case .lilac: return "Lilac"
        case .ice: return "Ice"
        case .graphite: return "Graphite"
        }
    }

    var colors: [Color] {
        switch self {
        case .aurora:
            return [Color(hex: 0x7CD7FF), Color(hex: 0xA78BFA)]
        case .sunset:
            return [Color(hex: 0xFFC46B), Color(hex: 0xFF6F91)]
        case .mint:
            return [Color(hex: 0x7CF2C8), Color(hex: 0x4FB6FF)]
        case .lilac:
            return [Color(hex: 0xC4A2FF), Color(hex: 0xF2A6E6)]
        case .ice:
            return [Color(hex: 0xD8F1FF), Color(hex: 0x9EC8FF)]
        case .graphite:
            return [Color(hex: 0xE7E7EA), Color(hex: 0x9A9AA1)]
        }
    }

    var primary: Color { colors.first ?? .white }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var softGradient: LinearGradient {
        LinearGradient(
            colors: colors.map { $0.opacity(0.55) },
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// How the island's own surface is filled.
enum NotchBackground: String, Codable, CaseIterable, Identifiable {
    case black
    case glass

    var id: String { rawValue }
    var title: String { self == .black ? "Black" : "Liquid glass" }
}

enum TemperatureUnit: String, Codable, CaseIterable, Identifiable {
    case celsius
    case fahrenheit

    var id: String { rawValue }
    var title: String { self == .celsius ? "Celsius" : "Fahrenheit" }
    var symbol: String { self == .celsius ? "°C" : "°F" }

    /// Open-Meteo always answers in Celsius, so every number goes through here.
    func convert(_ celsius: Double) -> Double {
        self == .celsius ? celsius : celsius * 9 / 5 + 32
    }
}

// MARK: - Settings

struct NotchSettings: Codable, Equatable {
    // Layout
    var leftWidgets: [WidgetKind] = [.calendar, .weather]
    var rightWidgets: [WidgetKind] = [.music, .battery]
    /// Optional so settings files written before the middle slot still decode.
    /// nil means "never configured", which shows the clock in the middle.
    var centerWidgets: [WidgetKind]? = nil

    var resolvedCenterWidgets: [WidgetKind] { centerWidgets ?? [.clock] }

    // Appearance
    var accent: AccentPreset = .aurora
    var cornerRadius: Double = 26
    var shadowStrength: Double = 0.55
    var borderGlow: Double = 0.5
    var grainEnabled: Bool = true
    /// nil means "never configured", which is the solid black the app shipped with.
    var background: NotchBackground? = nil
    var resolvedBackground: NotchBackground { background ?? .black }
    /// 0 is glass you can see straight through, 1 is heavy frost.
    var glassStrength: Double? = nil
    var resolvedGlassStrength: Double { min(1, max(0, glassStrength ?? 0.55)) }

    // Geometry
    var notchWidth: Double = 210
    var notchHeight: Double = 32
    var expandedWidth: Double = 940
    var expandedHeight: Double = 132
    var musicWidth: Double = 1000
    var musicHeight: Double = 288
    var overMenuBar: Bool = true

    // Behaviour
    var expandOnHover: Bool = true
    var clickToExpand: Bool = true
    var autoCollapseDelay: Double = 0.34
    var musicFocusOnHover: Bool = true
    var hudEnabled: Bool = true
    var hideInFullscreen: Bool = true
    var launchAtLogin: Bool = false

    // Media
    var showLyrics: Bool = true
    var showVisualizer: Bool = true

    // Motion
    var springResponse: Double = 0.38
    var springDamping: Double = 0.74
    var reduceMotion: Bool = false

    // Environment
    var temperatureUnit: TemperatureUnit = .celsius

    static let `default` = NotchSettings()
}

struct NotchPreset: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var settings: NotchSettings
    var createdAt: Date = Date()
}

// MARK: - Runtime state

enum NotchMode: String {
    case collapsed
    case wings
    case music
    case shelf
    case timer

    var isExpanded: Bool { self != .collapsed }
}

struct HUDPayload: Equatable {
    enum Kind: Equatable { case volume, brightness, mute }
    var kind: Kind
    var value: Double
}

// MARK: - Small helpers

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension TimeInterval {
    /// "3:42" or "1:02:03"
    var clockString: String {
        let total = max(0, Int(self.rounded(.down)))
        let s = total % 60
        let m = (total / 60) % 60
        let h = total / 3600
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    /// "in 12m", "in 3h", "now"
    var relativeShort: String {
        if self <= 0 { return "now" }
        if self < 60 { return "in \(Int(self))s" }
        if self < 3600 { return "in \(Int(self / 60))m" }
        let hours = Int(self / 3600)
        if hours < 24 { return "in \(hours)h" }
        return "in \(hours / 24)d"
    }
}

extension Date {
    func isSameDay(as other: Date) -> Bool {
        Calendar.current.isDate(self, inSameDayAs: other)
    }
}
