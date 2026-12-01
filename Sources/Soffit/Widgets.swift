import SwiftUI
import AppKit

// MARK: - Chip shell

struct WidgetChip: View {
    @ObservedObject var env: AppEnvironment
    var kind: WidgetKind

    @State private var hovering = false

    var body: some View {
        content
            .frame(width: kind.chipWidth, height: DS.chipHeight)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.055 : 0))
            )
            .animation(.easeInOut(duration: 0.16), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .clock: ClockChip(env: env)
        case .calendar: CalendarChip(env: env, service: env.calendar)
        case .reminders: RemindersChip(service: env.reminders)
        case .weather: WeatherChip(env: env, service: env.weather)
        case .battery: BatteryChip(service: env.battery)
        case .systemStats: SystemChip(service: env.stats)
        case .music: MusicChip(env: env, service: env.media)
        case .audiobook: AudiobookChip(env: env, service: env.media)
        case .timer: TimerChip(env: env, service: env.timers)
        case .clipboard: ClipboardChip(env: env, service: env.clipboard)
        case .notes: NotesChip(env: env, service: env.notes)
        case .focus: FocusChip(env: env, service: env.focus, shortcuts: env.shortcuts)
        case .shortcuts: ShortcutsChip(service: env.shortcuts)
        case .visualizer: VisualizerChip(service: env.media)
        case .keepAwake: KeepAwakeChip(env: env, service: env.keepAwake)
        }
    }
}

private extension AppEnvironment {
    var accentColor: Color { settings.accent.primary }
}

// MARK: - Clock

struct ClockChip: View {
    @ObservedObject var env: AppEnvironment

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 3) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(DS.mono(22, .semibold))
                    .foregroundStyle(DS.primary)
                Text(context.date, format: .dateTime.weekday(.wide).day())
                    .font(DS.label(9.5, .medium))
                    .foregroundStyle(DS.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
        }
    }
}

// MARK: - Calendar

struct CalendarChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: CalendarService

    private var next: CalendarEvent? { service.nextEvent }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(.system(size: 10, weight: .semibold))
                Text(service.authorized ? (next == nil ? "No events" : "Up next") : "Calendar")
                    .font(DS.label(10, .semibold))
                Spacer(minLength: 0)
                if service.authorized {
                    Text("\(service.todayEvents.count)")
                        .font(DS.mono(9.5, .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
            }
            .foregroundStyle(DS.tertiary)

            if !service.authorized {
                Text("Allow access")
                    .font(DS.label(11.5, .semibold))
                    .foregroundStyle(DS.primary)
                Text("Click to connect")
                    .font(DS.label(10.5))
                    .foregroundStyle(DS.secondary)
                Spacer(minLength: 0)
            } else if let event = next {
                Text(event.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .font(DS.label(12, .semibold))
                    .foregroundStyle(DS.primary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Circle().fill(Color(nsColor: event.calendarColor)).frame(width: 5, height: 5)
                    Text(event.isNow ? "Now" : event.start.formatted(date: .omitted, time: .shortened))
                        .font(DS.mono(10, .medium))
                        .foregroundStyle(DS.secondary)
                    Text(event.isNow ? "until \(event.end.formatted(date: .omitted, time: .shortened))" : event.start.timeIntervalSinceNow.relativeShort)
                        .font(DS.label(10))
                        .foregroundStyle(DS.tertiary)
                }
                Spacer(minLength: 0)
            } else {
                Text("Clear day")
                    .font(DS.label(12, .semibold))
                    .foregroundStyle(DS.primary)
                Text("Nothing scheduled")
                    .font(DS.label(10.5))
                    .foregroundStyle(DS.secondary)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture {
            if !service.authorized {
                service.requestAccess()
            } else {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
            }
        }
    }
}

// MARK: - Reminders

struct RemindersChip: View {
    @ObservedObject var service: RemindersService

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "checklist")
                    .font(.system(size: 10, weight: .semibold))
                Text("Reminders")
                    .font(DS.label(10, .semibold))
                Spacer(minLength: 0)
                Text("\(service.items.count)")
                    .font(DS.mono(9.5, .semibold))
            }
            .foregroundStyle(DS.tertiary)

            if !service.authorized {
                Text("Allow access")
                    .font(DS.label(11.5, .semibold))
                    .foregroundStyle(DS.primary)
                Text("Click to connect")
                    .font(DS.label(10.5))
                    .foregroundStyle(DS.secondary)
            } else if service.items.isEmpty {
                Text("All clear")
                    .font(DS.label(13, .semibold))
                    .foregroundStyle(DS.primary)
                Text("Nothing due")
                    .font(DS.label(10.5))
                    .foregroundStyle(DS.secondary)
            } else {
                ForEach(service.items.prefix(2)) { item in
                    Button {
                        service.complete(item)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "circle")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(DS.tertiary)
                            Text(item.title)
                                .font(DS.label(11, .medium))
                                .foregroundStyle(DS.primary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .onTapGesture {
            if !service.authorized { service.requestAccess() }
        }
    }
}

// MARK: - Weather

struct WeatherChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: WeatherService

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(temperatureText)
                        .font(DS.mono(23, .semibold))
                        .foregroundStyle(DS.primary)
                    Text(service.snapshot?.place ?? service.status)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .font(DS.label(9.5, .medium))
                        .foregroundStyle(DS.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: service.snapshot?.symbol ?? "cloud.sun.fill")
                    .font(.system(size: 15, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .opacity(0.9)
                    .foregroundStyle(env.settings.accent.primary.opacity(0.95))
            }
            Spacer(minLength: 0)
            Text(service.snapshot?.summary ?? "…")
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .font(DS.label(9.5, .medium))
                .foregroundStyle(DS.secondary)
            if let snapshot = service.snapshot, let today = snapshot.daily.first {
                let unit = env.store.settings.temperatureUnit
                HStack(spacing: 4) {
                    Text("H \(Int(unit.convert(today.1).rounded()))°")
                    Text("L \(Int(unit.convert(today.2).rounded()))°")
                }
                .font(DS.mono(9.5, .medium))
                .foregroundStyle(DS.tertiary)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture {
            service.refresh()
        }
    }

    private var temperatureText: String {
        guard let temp = service.snapshot?.temperature else { return "–°" }
        return "\(Int(env.store.settings.temperatureUnit.convert(temp).rounded()))°"
    }
}

// MARK: - Battery

struct BatteryChip: View {
    @ObservedObject var service: BatteryService

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(service.isCharging ? Color.green : DS.primary)
            Spacer(minLength: 0)
            Text(service.isPresent ? "\(Int((service.level * 100).rounded()))%" : "AC")
                .font(DS.mono(15, .semibold))
                .foregroundStyle(DS.primary)
            Text(service.isPresent ? subtitle : "Desktop")
                .font(DS.label(9.5, .medium))
                .foregroundStyle(DS.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var symbol: String {
        if !service.isPresent { return "powerplug.fill" }
        if service.isCharging { return "bolt.fill" }
        switch service.level {
        case ..<0.15: return "battery.25percent"
        case ..<0.5: return "battery.50percent"
        case ..<0.85: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private var subtitle: String {
        guard service.isPresent else { return "Plugged in" }
        if service.isCharging { return "Charging" }
        guard let minutes = service.minutesRemaining else { return "On battery" }
        if minutes >= 60 { return "\(minutes / 60)h \(minutes % 60)m left" }
        return "\(minutes)m left"
    }
}

// MARK: - System

struct SystemChip: View {
    @ObservedObject var service: SystemStatsService

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: "cpu")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.secondary)
            Spacer(minLength: 0)
            Text("\(Int((service.cpu * 100).rounded()))%")
                .font(DS.mono(14, .semibold))
                .foregroundStyle(DS.primary)
            VStack(alignment: .leading, spacing: 3) {
                MeterBar(progress: service.memory, tint: DS.primary.opacity(0.65), height: 2.5)
                Text("RAM \(Int((service.memory * 100).rounded()))%")
                    .font(DS.label(9, .medium))
                    .foregroundStyle(DS.tertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Music

struct MusicChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: MediaService

    var body: some View {
        HStack(spacing: 10) {
            artwork
            VStack(alignment: .leading, spacing: 3) {
                Text(service.nowPlaying?.title ?? "Not playing")
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .font(DS.label(11.5, .semibold))
                    .foregroundStyle(DS.primary)
                    .lineLimit(1)
                Text(service.nowPlaying?.artist ?? "Spotify · Music")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .font(DS.label(9.5))
                    .foregroundStyle(DS.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let track = service.nowPlaying {
                    MeterBar(progress: track.progress, tint: env.settings.accent.primary, height: 2.5)
                    Text(timePair(track))
                        .font(DS.mono(9, .medium))
                        .foregroundStyle(DS.tertiary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture { env.controller?.showMusicFocus() }
    }

    private var artwork: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.white.opacity(0.06))
            .frame(width: 44, height: 44)
            .overlay {
                if let image = service.artwork {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.28))
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if service.isPlaying {
                    EqualizerBars(isAnimating: true, barCount: 3, color: .white, size: 9)
                        .padding(4)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .offset(x: 4, y: 4)
                }
            }
    }

    private func timePair(_ track: NowPlaying) -> String {
        "\(track.currentPosition.clockString) / \(track.duration.clockString)"
    }
}

// MARK: - Audiobook

struct AudiobookChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: MediaService

    private var audiobook: NowPlaying? {
        guard let track = service.nowPlaying else { return nil }
        return track.isAudiobook ? track : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "book.pages.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text("Audiobook")
                    .font(DS.label(10, .semibold))
                Spacer(minLength: 0)
                if let book = audiobook, book.isPlaying {
                    EqualizerBars(isAnimating: true, barCount: 3, color: .white.opacity(0.7), size: 8)
                }
            }
            .foregroundStyle(DS.tertiary)

            if let book = audiobook {
                Text(book.title)
                    .font(DS.label(12.5, .semibold))
                    .foregroundStyle(DS.primary)
                    .lineLimit(2)
                Text(book.chapter ?? book.artist)
                    .font(DS.label(10))
                    .foregroundStyle(DS.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                MeterBar(progress: book.progress, tint: env.settings.accent.primary, height: 2.5)
            } else {
                Text("Apple Books")
                    .font(DS.label(12.5, .semibold))
                    .foregroundStyle(DS.primary)
                Text("Transport works on any book")
                    .font(DS.label(10))
                    .foregroundStyle(DS.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button {
                        MediaKeySender.send(.previous)
                    } label: {
                        Image(systemName: "backward.fill").font(.system(size: 9))
                    }
                    .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.8)))

                    Button {
                        MediaKeySender.send(.toggle)
                    } label: {
                        Image(systemName: "play.fill").font(.system(size: 9))
                    }
                    .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.9)))

                    Button {
                        MediaKeySender.send(.next)
                    } label: {
                        Image(systemName: "forward.fill").font(.system(size: 9))
                    }
                    .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.8)))

                    Spacer(minLength: 0)

                    Button {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Books.app"))
                    } label: {
                        Image(systemName: "arrow.up.forward.app").font(.system(size: 9))
                    }
                    .buttonStyle(SoftButtonStyle(tint: .white.opacity(0.5)))
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }
}

// MARK: - Timer

struct TimerChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: TimerService

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "timer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.secondary)
            Spacer(minLength: 0)
            if let timer = service.timers.first {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(timer.remaining.clockString)
                        .font(DS.mono(15, .semibold))
                        .foregroundStyle(DS.primary)
                }
                Text(timer.label)
                    .font(DS.label(9, .medium))
                    .foregroundStyle(DS.tertiary)
                    .lineLimit(1)
            } else {
                Text("Start")
                    .font(DS.label(12.5, .semibold))
                    .foregroundStyle(DS.primary)
                Text("Set time")
                    .font(DS.label(9.5, .medium))
                    .foregroundStyle(DS.tertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if let timer = service.timers.first {
                service.remove(timer)
            } else {
                env.controller?.showTimerSetup()
            }
        }
    }
}

// MARK: - Keep awake

struct KeepAwakeChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: KeepAwakeService

    var body: some View {
        ZStack {
            TimelineView(.periodic(from: .now, by: 5)) { _ in
                content
            }
            // The whole chip is the menu's button, so the pointer only has to
            // land anywhere on it to pick a length.
            Menu {
                items
            } label: {
                Color.clear
                    .contentShape(Rectangle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: service.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                    .font(.system(size: 10, weight: .semibold))
                Text("Keep awake")
                    .font(DS.label(10, .semibold))
                Spacer(minLength: 0)
                if service.isActive {
                    Circle()
                        .fill(env.settings.accent.primary)
                        .frame(width: 5, height: 5)
                }
            }
            .foregroundStyle(service.isActive ? env.settings.accent.primary : DS.tertiary)

            Spacer(minLength: 0)

            Text(headline)
                .font(DS.mono(16, .semibold))
                .foregroundStyle(service.isActive ? DS.primary : DS.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(service.isActive ? "Tap to change" : "Choose a time")
                .font(DS.label(9.5, .medium))
                .foregroundStyle(DS.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var items: some View {
        if service.isActive {
            Button("Turn off") { service.deactivate() }
            Divider()
        }
        ForEach(KeepAwakeService.presets, id: \.self) { minutes in
            Button(KeepAwakeService.label(for: minutes)) { hold(for: minutes) }
        }
        Divider()
        Button("Custom…") {
            let fallback = KeepAwakeService.preferredMinutes > 0 ? KeepAwakeService.preferredMinutes : 45
            // The menu is still closing; ask once it is gone.
            DispatchQueue.main.async {
                if let minutes = KeepAwakePrompt.ask(defaultMinutes: fallback) {
                    hold(for: minutes)
                }
            }
        }
        Button("Until I turn it off") { hold(for: 0) }
    }

    private func hold(for minutes: Int) {
        KeepAwakeService.setPreferredMinutes(minutes)
        service.activate(minutes: minutes)
    }

    private var headline: String {
        guard service.isActive else { return "Off" }
        guard let remaining = service.remaining else { return "On" }
        if remaining >= 3600 {
            let hours = Int(remaining) / 3600
            let minutes = (Int(remaining) % 3600) / 60
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        if remaining >= 60 { return "\(Int(remaining) / 60)m" }
        return "\(Int(remaining))s"
    }
}

// MARK: - Clipboard

struct ClipboardChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: ClipboardService

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text("Clipboard")
                    .font(DS.label(10, .semibold))
                Spacer(minLength: 0)
                Text("\(service.items.count)")
                    .font(DS.mono(9.5, .semibold))
            }
            .foregroundStyle(DS.tertiary)

            if service.items.isEmpty {
                Text("Nothing copied")
                    .font(DS.label(12.5, .semibold))
                    .foregroundStyle(DS.primary)
                Text("Copy something to keep it")
                    .font(DS.label(10))
                    .foregroundStyle(DS.secondary)
            } else {
                ForEach(service.items.prefix(2)) { item in
                    Button {
                        service.copy(item)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.kind == .image ? "photo" : "text.alignleft")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(DS.tertiary)
                            Text(item.preview)
                                .font(DS.label(10.5))
                                .foregroundStyle(DS.secondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
    }
}

// MARK: - Notes

struct NotesChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: NotesService

    @State private var draft: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "scribble.variable")
                    .font(.system(size: 10, weight: .semibold))
                Text("Quick note")
                    .font(DS.label(10, .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(DS.tertiary)

            TextField("Write something…", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(DS.label(11))
                .foregroundStyle(DS.primary)
                .focused($focused)
                .lineLimit(1...3)
                .onSubmit { service.updateCurrent(draft) }
                .onChange(of: focused) { _, isFocused in
                    if !isFocused { service.updateCurrent(draft) }
                }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .onAppear { draft = service.current?.text ?? "" }
    }
}

// MARK: - Focus

struct FocusChip: View {
    @ObservedObject var env: AppEnvironment
    @ObservedObject var service: FocusService
    @ObservedObject var shortcuts: ShortcutsService

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "moon.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.secondary)
            Spacer(minLength: 0)
            Text("Focus")
                .font(DS.label(12, .semibold))
                .foregroundStyle(DS.primary)
            Text(service.shortcutName ?? "Set a shortcut")
                .font(DS.label(9, .medium))
                .foregroundStyle(DS.tertiary)
                .lineLimit(2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if let name = service.shortcutName {
                shortcuts.run(name)
            }
        }
    }
}

// MARK: - Shortcuts

struct ShortcutsChip: View {
    @ObservedObject var service: ShortcutsService

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.secondary)
            Spacer(minLength: 0)
            if let name = service.names.first {
                Text(name)
                    .font(DS.label(10.5, .semibold))
                    .foregroundStyle(DS.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            } else {
                Text("Shortcuts")
                    .font(DS.label(11, .semibold))
                    .foregroundStyle(DS.primary)
                Text("None found")
                    .font(DS.label(9))
                    .foregroundStyle(DS.tertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if let name = service.names.first { service.run(name) }
        }
    }
}

// MARK: - Visualiser

struct VisualizerChip: View {
    @ObservedObject var service: MediaService

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "waveform")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.secondary)
            Spacer(minLength: 0)
            EqualizerBars(isAnimating: service.isPlaying, barCount: 5, color: .white.opacity(0.85), size: 18)
            Text(service.isPlaying ? "Live" : "Idle")
                .font(DS.label(9, .medium))
                .foregroundStyle(DS.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
