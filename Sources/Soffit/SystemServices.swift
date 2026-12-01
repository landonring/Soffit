import Foundation
import AppKit
import Combine
import IOKit.ps
import IOKit.pwr_mgt
import CoreAudio
import CoreLocation
import EventKit
import UserNotifications
import ApplicationServices

// MARK: - Battery

@MainActor
final class BatteryService: ObservableObject {
    @Published private(set) var level: Double = 0
    @Published private(set) var isCharging = false
    @Published private(set) var isPluggedIn = false
    @Published private(set) var isPresent = false
    @Published private(set) var minutesRemaining: Int?
    @Published private(set) var cycleCount: Int?
    @Published private(set) var condition: String?

    private var timer: Timer?

    init() {
        refresh()
        readHealth()
        let timer = Timer(timeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func refresh() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            isPresent = false
            return
        }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else { continue }
            guard let type = description[kIOPSTypeKey] as? String, type == kIOPSInternalBatteryType else { continue }

            isPresent = true
            level = (description[kIOPSCurrentCapacityKey] as? Double ?? 0) / 100
            isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
            let state = description[kIOPSPowerSourceStateKey] as? String
            isPluggedIn = state == kIOPSACPowerValue
            if let minutes = description[kIOPSTimeToEmptyKey] as? Int, minutes > 0 {
                minutesRemaining = minutes
            } else if let minutes = description[kIOPSTimeToFullChargeKey] as? Int, minutes > 0, minutes < 600 {
                minutesRemaining = minutes
            } else {
                minutesRemaining = nil
            }
            return
        }
        isPresent = false
    }

    private func readHealth() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }

        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }

        cycleCount = property("CycleCount") as? Int
        condition = property("BatteryHealth") as? String
    }
}

// MARK: - System stats

@MainActor
final class SystemStatsService: ObservableObject {
    @Published private(set) var cpu: Double = 0
    @Published private(set) var memory: Double = 0
    @Published private(set) var downloadRate: Double = 0
    @Published private(set) var uploadRate: Double = 0

    private var timer: Timer?
    private var lastCPU: (busy: Double, total: Double)?
    private var lastNetwork: (received: Double, sent: Double, date: Date)?
    private var isSampling = false

    init() {
        sample()
        let timer = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func sample() {
        guard !isSampling else { return }
        isSampling = true
        defer { isSampling = false }

        cpu = readCPU()
        memory = readMemory()
        let network = readNetwork()
        if let last = lastNetwork {
            let interval = max(0.5, Date().timeIntervalSince(last.date))
            downloadRate = max(0, (network.received - last.received) / interval)
            uploadRate = max(0, (network.sent - last.sent) / interval)
        }
        lastNetwork = (network.received, network.sent, Date())
    }

    private func readCPU() -> Double {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return cpu }

        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(bitPattern: info),
                vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            )
        }

        var busy: Double = 0
        var total: Double = 0
        for index in 0..<Int(cpuCount) {
            let base = index * Int(CPU_STATE_MAX)
            let user = Double(info[base + Int(CPU_STATE_USER)])
            let system = Double(info[base + Int(CPU_STATE_SYSTEM)])
            let nice = Double(info[base + Int(CPU_STATE_NICE)])
            let idle = Double(info[base + Int(CPU_STATE_IDLE)])
            busy += user + system + nice
            total += user + system + nice + idle
        }

        defer { lastCPU = (busy, total) }
        guard let last = lastCPU else { return 0 }
        let deltaBusy = busy - last.busy
        let deltaTotal = total - last.total
        guard deltaTotal > 0 else { return cpu }
        return min(1, max(0, deltaBusy / deltaTotal))
    }

    private func readMemory() -> Double {
        var stats = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &size)
            }
        }
        guard result == KERN_SUCCESS else { return memory }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let used = Double(stats.active_count + stats.wire_count + stats.compressor_page_count) * Double(pageSize)
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        guard total > 0 else { return memory }
        return min(1, used / total)
    }

    private func readNetwork() -> (received: Double, sent: Double) {
        var addresses: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addresses) == 0, let first = addresses else { return (0, 0) }
        defer { freeifaddrs(addresses) }

        var received: Double = 0
        var sent: Double = 0
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            if let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
               let data = interface.ifa_data {
                let name = String(cString: interface.ifa_name)
                if !name.hasPrefix("lo") {
                    let networkData = data.assumingMemoryBound(to: if_data.self).pointee
                    received += Double(networkData.ifi_ibytes)
                    sent += Double(networkData.ifi_obytes)
                }
            }
            pointer = interface.ifa_next
        }
        return (received, sent)
    }

    var downloadLabel: String { Self.rateLabel(downloadRate) }
    var uploadLabel: String { Self.rateLabel(uploadRate) }

    static func rateLabel(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond < 1024 { return String(format: "%.0f B/s", bytesPerSecond) }
        if bytesPerSecond < 1024 * 1024 { return String(format: "%.0f KB/s", bytesPerSecond / 1024) }
        return String(format: "%.1f MB/s", bytesPerSecond / (1024 * 1024))
    }
}

// MARK: - Clipboard

struct ClipItem: Identifiable, Equatable {
    enum Kind { case text, image, files }
    let id = UUID()
    var kind: Kind
    var text: String
    var image: NSImage?
    var date: Date
    var pinned: Bool = false

    var preview: String {
        switch kind {
        case .text: return text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        case .image: return "Image"
        case .files: return text
        }
    }

    static func == (lhs: ClipItem, rhs: ClipItem) -> Bool { lhs.id == rhs.id }
}

@MainActor
final class ClipboardService: ObservableObject {
    @Published private(set) var items: [ClipItem] = []
    @Published var search: String = ""

    private var timer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private let limit = 40

    var filtered: [ClipItem] {
        guard !search.isEmpty else { return items }
        return items.filter { $0.preview.localizedCaseInsensitiveContains(search) }
    }

    init() {
        let timer = Timer(timeInterval: 0.8, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        // Ignore our own copies so pasting back doesn't duplicate history.
        if let string = pasteboard.string(forType: .string), !string.isEmpty {
            if items.first?.text == string { return }
            insert(ClipItem(kind: .text, text: string, date: Date()))
        } else if let image = NSImage(pasteboard: pasteboard) {
            insert(ClipItem(kind: .image, text: "", image: image, date: Date()))
        } else if let urls = pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty {
            insert(ClipItem(kind: .files, text: urls.map(\.lastPathComponent).joined(separator: ", "), date: Date()))
        }
    }

    private func insert(_ item: ClipItem) {
        items.insert(item, at: 0)
        if items.count > limit {
            if let index = items.lastIndex(where: { !$0.pinned }) {
                items.remove(at: index)
            } else {
                items.removeLast()
            }
        }
    }

    func copy(_ item: ClipItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch item.kind {
        case .text, .files:
            pasteboard.setString(item.text, forType: .string)
        case .image:
            if let image = item.image { pasteboard.writeObjects([image]) }
        }
        lastChangeCount = pasteboard.changeCount
    }

    func togglePin(_ item: ClipItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].pinned.toggle()
    }

    func clear() {
        items.removeAll { !$0.pinned }
    }
}

// MARK: - Timers

struct NotchTimer: Identifiable, Equatable {
    let id = UUID()
    var label: String
    var endDate: Date
    var duration: TimeInterval
    var pausedRemaining: TimeInterval?

    var remaining: TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        return max(0, endDate.timeIntervalSinceNow)
    }

    var isPaused: Bool { pausedRemaining != nil }
    var isFinished: Bool { remaining <= 0 && !isPaused }
    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / duration))
    }
}

@MainActor
final class TimerService: ObservableObject {
    @Published private(set) var timers: [NotchTimer] = []
    @Published private(set) var stopwatchStarted: Date?
    @Published private(set) var stopwatchStopped: TimeInterval = 0

    private var ticker: Timer?

    init() {
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sweep() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func sweep() {
        let finished = timers.filter(\.isFinished)
        if !finished.isEmpty {
            notify(finished)
            timers.removeAll { $0.isFinished }
        }
    }

    func start(minutes: Double, label: String = "Timer") {
        let duration = max(1, minutes * 60)
        timers.append(NotchTimer(label: label, endDate: Date().addingTimeInterval(duration), duration: duration))
    }

    func toggle(_ timer: NotchTimer) {
        guard let index = timers.firstIndex(where: { $0.id == timer.id }) else { return }
        if let paused = timers[index].pausedRemaining {
            timers[index].endDate = Date().addingTimeInterval(paused)
            timers[index].pausedRemaining = nil
        } else {
            timers[index].pausedRemaining = timers[index].remaining
        }
    }

    func remove(_ timer: NotchTimer) {
        timers.removeAll { $0.id == timer.id }
    }

    var shortestRemaining: TimeInterval? {
        timers.map(\.remaining).min()
    }

    // Stopwatch
    var stopwatchElapsed: TimeInterval {
        guard let started = stopwatchStarted else { return stopwatchStopped }
        return stopwatchStopped + Date().timeIntervalSince(started)
    }

    func toggleStopwatch() {
        if let started = stopwatchStarted {
            stopwatchStopped += Date().timeIntervalSince(started)
            stopwatchStarted = nil
        } else {
            stopwatchStarted = Date()
        }
    }

    func resetStopwatch() {
        stopwatchStarted = nil
        stopwatchStopped = 0
    }

    private func notify(_ timers: [NotchTimer]) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else {
                NSSound.beep()
                return
            }
            for timer in timers {
                let content = UNMutableNotificationContent()
                content.title = "Timer finished"
                content.body = timer.label
                content.sound = .default
                let request = UNNotificationRequest(identifier: timer.id.uuidString, content: content, trigger: nil)
                center.add(request)
            }
        }
    }
}

// MARK: - Notes

struct QuickNote: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var text: String
    var date: Date = Date()
}

@MainActor
final class NotesService: ObservableObject {
    @Published var notes: [QuickNote] = [] {
        didSet { save() }
    }

    init() {
        if let data = try? Data(contentsOf: Paths.notes),
           let decoded = try? JSONDecoder.soffit.decode([QuickNote].self, from: data) {
            notes = decoded
        }
    }

    var current: QuickNote? { notes.first }

    func updateCurrent(_ text: String) {
        if notes.isEmpty {
            notes = [QuickNote(text: text)]
        } else {
            notes[0].text = text
            notes[0].date = Date()
        }
    }

    func addNote() {
        notes.insert(QuickNote(text: ""), at: 0)
    }

    func delete(_ note: QuickNote) {
        notes.removeAll { $0.id == note.id }
    }

    private func save() {
        guard let data = try? JSONEncoder.soffit.encode(notes) else { return }
        try? data.write(to: Paths.notes, options: .atomic)
    }
}

// MARK: - Shortcuts

@MainActor
final class ShortcutsService: ObservableObject {
    @Published private(set) var names: [String] = []
    @Published private(set) var lastRun: String?

    func refresh() {
        Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            guard (try? process.run()) != nil else { return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let output = String(data: data, encoding: .utf8) ?? ""
            let names = output
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            await MainActor.run { self.names = names }
        }
    }

    func run(_ name: String) {
        lastRun = name
        Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["run", name]
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            try? process.run()
        }
    }
}

// MARK: - Focus

@MainActor
final class FocusService: ObservableObject {
    /// macOS exposes no public API to read or change Focus, so Soffit runs the
    /// user's own Focus shortcut instead of pretending it can see the state.
    @Published var shortcutName: String? {
        didSet { UserDefaults.standard.set(shortcutName, forKey: Self.defaultsKey) }
    }
    @Published private(set) var availableShortcuts: [String] = []

    private static let defaultsKey = "soffit.focusShortcut"

    init() {
        shortcutName = UserDefaults.standard.string(forKey: Self.defaultsKey)
        if shortcutName == nil { shortcutName = "Toggle Focus" }
    }

    func updateAvailable(_ names: [String]) {
        availableShortcuts = names
    }

    func refresh() {}
}

// MARK: - HUD

@MainActor
final class HUDService: ObservableObject {
    private var brightnessTimer: Timer?
    private var lastBrightness: Double?
    private var lastVolume: Double?

    weak var controller: NotchController?

    private let displayServices = DisplayServicesHandle()

    init() {
        installVolumeListener()
    }

    func startBrightnessPolling() {
        guard brightnessTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollBrightness() }
        }
        RunLoop.main.add(timer, forMode: .common)
        brightnessTimer = timer
    }

    private func pollBrightness() {
        guard let value = displayServices.brightness() else { return }
        defer { lastBrightness = value }
        guard let last = lastBrightness, abs(value - last) > 0.02 else { return }
        controller?.showHUD(HUDPayload(kind: .brightness, value: value))
    }

    private func installVolumeListener() {
        guard let device = defaultOutputDevice() else { return }
        var address = volumeAddress()
        lastVolume = readVolume()

        AudioObjectAddPropertyListenerBlock(device, &address, DispatchQueue.main) { [weak self] _, _ in
            guard let self else { return }
            let value = self.readVolume()
            guard let value else { return }
            defer { self.lastVolume = value }
            guard let last = self.lastVolume, abs(value - last) > 0.005 else { return }
            self.controller?.showHUD(HUDPayload(kind: value <= 0.001 ? .mute : .volume, value: value))
        }
    }

    private func volumeAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private func defaultOutputDevice() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &device
        )
        guard status == noErr, device != 0 else { return nil }
        return device
    }

    private func readVolume() -> Double? {
        guard let device = defaultOutputDevice() else { return nil }
        var address = volumeAddress()
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume)
        guard status == noErr else { return nil }
        return Double(volume)
    }
}

final class DisplayServicesHandle {
    private typealias GetBrightness = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private var getter: GetBrightness?

    init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let handle = dlopen(path, RTLD_NOW) else { return }
        if let symbol = dlsym(handle, "DisplayServicesGetBrightness") {
            getter = unsafeBitCast(symbol, to: GetBrightness.self)
        }
    }

    func brightness() -> Double? {
        guard let getter else { return nil }
        var value: Float = 0
        let display = CGMainDisplayID()
        guard getter(display, &value) == 0 else { return nil }
        return Double(value)
    }
}

// MARK: - Permissions

@MainActor
final class PermissionService: ObservableObject {
    struct Item: Identifiable {
        let id: String
        var title: String
        var detail: String
        var granted: Bool
        var pane: String
    }

    @Published private(set) var items: [Item] = []

    @Published private(set) var pending: Set<String> = []
    @Published private(set) var hint: [String: String] = [:]
    private var automation: [String: Bool] = [:]
    private var observers: [NSObjectProtocol] = []

    init() {
        let token = NotificationCenter.default.addObserver(
            forName: .soffitAutomationGranted,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let key = note.object as? String else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                self.automation[key] = true
                self.hint[key] = nil
                self.rebuild()
            }
        }
        observers.append(token)
    }

    func refresh() {
        rebuild()
    }

    func request(_ item: Item) {
        switch item.id {
        case "automation.spotify":
            requestAutomation(app: "Spotify", key: "automation.spotify")
        case "automation.music":
            requestAutomation(app: "Music", key: "automation.music")
        case "calendar":
            requestCalendars()
        case "reminders":
            requestReminders()
        case "location":
            NotificationCenter.default.post(name: .soffitRequestLocation, object: nil)
        default:
            openSettings(for: item)
        }
    }

    /// Sends a real Apple event so macOS raises its Automation prompt and
    /// records Soffit under System Settings › Automation. The event is
    /// harmless: it only asks the player for its state.
    func requestAutomation(app: String, key: String) {
        guard !pending.contains(key) else { return }
        pending.insert(key)
        hint[key] = nil
        rebuild()

        Task { @MainActor in
            let script = "tell application \"\(app)\" to get player state as string"
            let (output, error) = await AppleScriptRunner.runDetailed(script, timeout: 60)
            self.pending.remove(key)

            if output != nil {
                self.automation[key] = true
                self.hint[key] = nil
            } else if error == -1743 {
                self.automation[key] = false
                self.hint[key] = "Denied. Turn on Soffit under System Settings › Automation."
                self.openAutomationSettings()
            } else if error == -1728 || error == -600 {
                self.automation[key] = false
                self.hint[key] = "\(app) is not running."
            } else if error == -1 {
                self.automation[key] = false
                self.hint[key] = "macOS never answered. Quit Soffit, open it from Finder, then press Allow again."
            } else {
                self.automation[key] = false
                self.hint[key] = error.map { "macOS error \($0)." } ?? "No answer from \(app)."
            }
            self.rebuild()
        }
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    private func rebuild() {
        let calendarStatus = EKEventStore.authorizationStatus(for: .event)
        let remindersStatus = EKEventStore.authorizationStatus(for: .reminder)
        let locationStatus = CLLocationManager().authorizationStatus
        let accessibility = AXIsProcessTrusted()

        var items: [Item] = [
            Item(
                id: "automation.spotify",
                title: "Control Spotify",
                detail: "Read the current track and control playback",
                granted: automation["automation.spotify"] ?? false,
                pane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
            ),
            Item(
                id: "automation.music",
                title: "Control Music",
                detail: "Read the current track and control playback",
                granted: automation["automation.music"] ?? false,
                pane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
            ),
            Item(
                id: "calendar",
                title: "Calendars",
                detail: "Show today's events and what's next",
                granted: calendarStatus == .fullAccess || calendarStatus == .authorized,
                pane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
            ),
            Item(
                id: "reminders",
                title: "Reminders",
                detail: "Show and tick off reminders",
                granted: remindersStatus == .fullAccess || remindersStatus == .authorized,
                pane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders"
            ),
            Item(
                id: "location",
                title: "Location",
                detail: "Local weather without typing a city",
                granted: locationStatus == .authorized || locationStatus == .authorizedAlways,
                pane: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices"
            ),
            Item(
                id: "accessibility",
                title: "Accessibility",
                detail: "Optional: media-key HUD takeover",
                granted: accessibility,
                pane: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
            )
        ]
        items.sort { ($0.granted ? 1 : 0) < ($1.granted ? 1 : 0) }
        self.items = items
    }

    func openSettings(for item: Item) {
        if let url = URL(string: item.pane) {
            NSWorkspace.shared.open(url)
        }
    }

    func requestCalendars() {
        EKEventStore().requestFullAccessToEvents { _, _ in }
    }

    func requestReminders() {
        EKEventStore().requestFullAccessToReminders { _, _ in }
    }
}

extension Notification.Name {
    static let soffitRequestLocation = Notification.Name("SoffitRequestLocation")
    static let soffitAutomationGranted = Notification.Name("SoffitAutomationGranted")
    static let soffitKeepAwakeChanged = Notification.Name("SoffitKeepAwakeChanged")
}

// MARK: - Keep awake

/// Holds a power assertion so the Mac does not fall asleep on its own.
/// The display may still dim or turn off; the system stays up.
@MainActor
final class KeepAwakeService: ObservableObject {
    @Published private(set) var isActive = false
    /// When the assertion releases itself; nil means it stays on until turned off.
    @Published private(set) var endsAt: Date?
    /// The duration the user picked, for the menu's checkmark.
    @Published private(set) var activeMinutes: Int?

    private var assertionID: IOPMAssertionID = 0
    private var expiryTimer: Timer?

    static let defaultsKey = "soffit.keepAwakeMinutes"
    /// Offered everywhere the feature is exposed.
    static let presets = [5, 10, 20, 40, 60]

    /// 0 means "until I turn it off".
    static var preferredMinutes: Int {
        let stored = UserDefaults.standard.object(forKey: defaultsKey) as? Int
        return stored ?? 20
    }

    static func setPreferredMinutes(_ minutes: Int) {
        UserDefaults.standard.set(minutes, forKey: defaultsKey)
    }

    static func label(for minutes: Int) -> String {
        if minutes <= 0 { return "Until I turn it off" }
        if minutes < 60 { return "\(minutes) min" }
        if minutes % 60 == 0 { return "\(minutes / 60) hr" }
        return "\(minutes) min"
    }

    var remaining: TimeInterval? {
        endsAt.map { max(0, $0.timeIntervalSinceNow) }
    }

    func toggle(minutes: Int?) {
        if isActive { deactivate() } else { activate(minutes: minutes) }
    }

    func activate(minutes: Int?) {
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
        }
        var id = IOPMAssertionID(0)
        let reason = "Soffit is keeping this Mac awake" as CFString
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &id
        )
        guard status == kIOReturnSuccess else {
            NSLog("Soffit: keep awake assertion failed (\(status))")
            return
        }
        assertionID = id
        isActive = true
        activeMinutes = (minutes ?? 0) > 0 ? minutes : nil
        applyDeadline(minutes: activeMinutes)
        NotificationCenter.default.post(name: .soffitKeepAwakeChanged, object: nil)
    }

    func deactivate() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
        }
        let wasActive = isActive
        isActive = false
        endsAt = nil
        activeMinutes = nil
        if wasActive {
            NotificationCenter.default.post(name: .soffitKeepAwakeChanged, object: nil)
        }
    }

    private func applyDeadline(minutes: Int?) {
        expiryTimer?.invalidate()
        expiryTimer = nil
        guard let minutes, minutes > 0 else {
            endsAt = nil
            return
        }
        let end = Date().addingTimeInterval(TimeInterval(minutes) * 60)
        endsAt = end
        let timer = Timer(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.deactivate() }
        }
        RunLoop.main.add(timer, forMode: .common)
        expiryTimer = timer
    }
}

@MainActor
enum KeepAwakePrompt {
    /// Asks for a custom number of minutes; nil when cancelled.
    static func ask(defaultMinutes: Int = 45) -> Int? {
        let alert = NSAlert()
        alert.messageText = "Keep awake for how long?"
        alert.informativeText = "Enter a number of minutes (1–1440)."
        alert.addButton(withTitle: "Start")
        alert.addButton(withTitle: "Cancel")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = "\(defaultMinutes)"
        field.stringValue = "\(defaultMinutes)"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let raw = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(raw) else { return nil }
        return min(max(value, 1), 1440)
    }
}
