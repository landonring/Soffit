import AppKit
import SwiftUI
import Combine
import Carbon.HIToolbox

// MARK: - Environment

@MainActor
final class AppEnvironment: ObservableObject {
    let store: SettingsStore
    let ui = NotchUIState()
    weak var controller: NotchController?

    let media = MediaService()
    let calendar = CalendarService()
    let reminders = RemindersService()
    let weather = WeatherService()
    let battery = BatteryService()
    let stats = SystemStatsService()
    let clipboard = ClipboardService()
    let timers = TimerService()
    let notes = NotesService()
    let shortcuts = ShortcutsService()
    let focus = FocusService()
    let hud = HUDService()
    let shelf = ShelfService()
    let permissions = PermissionService()
    let keepAwake = KeepAwakeService()

    private var cancellables: Set<AnyCancellable> = []

    var settings: NotchSettings { store.settings }

    init(store: SettingsStore) {
        self.store = store
        ui.metrics = NotchMetrics.current(settings: store.settings)

        shortcuts.refresh()
        focus.updateAvailable(shortcuts.names)

        store.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        ui.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        media.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        keepAwake.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            forName: .soffitRequestLocation,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.weather.useCurrentLocation() }
        }
    }
}

@MainActor
final class NotchUIState: ObservableObject {
    @Published var mode: NotchMode = .collapsed
    @Published var metrics = NotchMetrics()
    @Published var hovered = false
    @Published var lyricsOpen = true
    @Published var hud: HUDPayload?
    @Published var hudVisible = false
    @Published var shelfItems: [ShelfItem] = []
    @Published var draggingFileOverNotch = false
}

struct ShelfItem: Identifiable, Equatable {
    let id = UUID()
    var url: URL
    var name: String
    var isDirectory: Bool
    var icon: NSImage?

    static func == (lhs: ShelfItem, rhs: ShelfItem) -> Bool { lhs.id == rhs.id }
}

// MARK: - Panel

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Reports hover geometrically without ever intercepting clicks.
final class HoverTrackingView: NSView {
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    /// The island itself, in this view's coordinates. The window is padded out so
    /// the shadow has room to fall, and that padding reaches well past the notch,
    /// so entering the window is not the same as arriving at the island: the
    /// pointer has to be over the island for the notch to open.
    var hoverRect: NSRect = .zero

    private var tracking: NSTrackingArea?
    private var inside = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { updateHover(for: event) }
    override func mouseMoved(with event: NSEvent) { updateHover(for: event) }

    /// Leaving the window always leaves the island.
    override func mouseExited(with event: NSEvent) { setInside(false) }

    private func updateHover(for event: NSEvent) {
        setInside(hoverRect.contains(convert(event.locationInWindow, from: nil)))
    }

    private func setInside(_ value: Bool) {
        guard value != inside else { return }
        inside = value
        if value { onEnter?() } else { onExit?() }
    }
}

// MARK: - Spring

struct Spring {
    var value: CGFloat
    var target: CGFloat
    var velocity: CGFloat = 0

    init(value: CGFloat, target: CGFloat? = nil) {
        self.value = value
        self.target = target ?? value
    }

    var isSettled: Bool {
        abs(value - target) < 0.15 && abs(velocity) < 0.5
    }

    mutating func step(dt: CGFloat, response: CGFloat, damping: CGFloat) {
        let omega = (2 * .pi) / max(response, 0.08)
        let acceleration = -(omega * omega) * (value - target) - (2 * damping * omega) * velocity
        velocity += acceleration * dt
        value += velocity * dt

        if isSettled {
            value = target
            velocity = 0
        }
    }
}

// MARK: - Controller

@MainActor
final class NotchController: NSObject {
    static let shadowPadding: CGFloat = 24

    let env: AppEnvironment
    private var panel: NotchPanel!
    private var hosting: NSHostingView<NotchRootView>!
    private var tracking: HoverTrackingView?

    private var springW: Spring
    private var springH: Spring
    private var animationTimer: Timer?
    private var collapseItem: DispatchWorkItem?
    /// Set when the user leaves the player for the widgets, so hovering the notch
    /// does not drag them straight back into the player while music is playing.
    private var musicHoverPaused = false
    private var hudHideItem: DispatchWorkItem?
    private var eventMonitors: [Any] = []
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?
    private var observers: [NSObjectProtocol] = []

    private let tickInterval: CGFloat = 1.0 / 60.0

    init(env: AppEnvironment) {
        self.env = env
        let metrics = env.ui.metrics
        let width = metrics.notchWidth
        let height = metrics.notchHeight
        self.springW = Spring(value: width)
        self.springH = Spring(value: height)
        super.init()

        env.controller = self
        env.hud.controller = self
        if env.settings.hudEnabled {
            env.hud.startBrightnessPolling()
        }
        buildPanel()
        installObservers()
        installEventMonitors()
        registerGlobalHotKey()
        applyFrame(display: true)
        panel.orderFrontRegardless()
    }

    // MARK: Setup

    private func buildPanel() {
        let panel = NotchPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none
        panel.acceptsMouseMovedEvents = true
        panel.isReleasedWhenClosed = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
        container.wantsLayer = true
        container.layer?.backgroundColor = .clear

        let hosting = NSHostingView(rootView: NotchRootView(env: env))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        hosting.layer?.backgroundColor = .clear
        container.addSubview(hosting)

        let tracking = HoverTrackingView(frame: container.bounds)
        tracking.autoresizingMask = [.width, .height]
        tracking.onEnter = { [weak self] in
            Task { @MainActor in self?.handleHoverEnter() }
        }
        tracking.onExit = { [weak self] in
            Task { @MainActor in self?.handleHoverExit() }
        }
        container.addSubview(tracking)

        panel.contentView = container
        self.panel = panel
        self.hosting = hosting
        self.tracking = tracking
    }

    private func installObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleScreenChange() }
        })

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.updateVisibility() }
        })

        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.updateVisibility() }
        })
    }

    private func installEventMonitors() {
        if let global = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown],
            handler: { [weak self] _ in
                Task { @MainActor in self?.collapseIfClickOutside() }
            }
        ) {
            eventMonitors.append(global)
        }

        if let local = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown],
            handler: { [weak self] event in
                Task { @MainActor in
                    guard let self else { return }
                    self.collapseIfClickOutside()
                    if self.panel.frame.contains(NSEvent.mouseLocation), self.env.ui.mode != .collapsed {
                        // Typing in the note or the clipboard search needs a key window.
                        self.panel.makeKey()
                    }
                }
                return event
            }
        ) {
            eventMonitors.append(local)
        }
    }

    private func registerGlobalHotKey() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, _, userData in
            guard let userData else { return noErr }
            let controller = Unmanaged<NotchController>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in controller.toggleFromHotKey() }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &hotKeyHandler
        )

        let hotKeyID = EventHotKeyID(signature: OSType(0x4E5443_48), id: 1)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_N),
            UInt32(optionKey | cmdKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    // MARK: Geometry

    private func contentSize(for mode: NotchMode) -> CGSize {
        let settings = env.settings
        let metrics = env.ui.metrics
        switch mode {
        case .collapsed:
            return CGSize(width: max(metrics.notchWidth, 140), height: max(metrics.notchHeight, 26))
        case .wings, .shelf:
            let width = max(CGFloat(settings.expandedWidth), minimumWingsWidth(settings))
            let plan = WingLayout.plan(width: width, settings: settings, notch: metrics.notchWidth)
            let base = max(CGFloat(settings.expandedHeight), plan.height)
            return CGSize(width: width, height: base + (mode == .shelf ? 34 : 0))
        case .music:
            return CGSize(width: max(CGFloat(settings.musicWidth), metrics.notchWidth + 320), height: CGFloat(settings.musicHeight))
        case .timer:
            return CGSize(width: max(CGFloat(settings.musicWidth), 780), height: 206)
        }
    }

    /// At least one widget per wing, plus the island's own slot.
    func minimumWingsWidth(_ settings: NotchSettings) -> CGFloat {
        let center = WingLayout.centerSlot(kinds: settings.resolvedCenterWidgets, notch: env.ui.metrics.notchWidth)
        return DS.widgetWidth * 2 + center + WingLayout.outer * 2 + 16
    }

    private func windowFrame(forContent size: CGSize) -> NSRect {
        let pad = Self.shadowPadding
        let settings = env.settings
        let metrics = env.ui.metrics
        let width = size.width + pad * 2
        let height = size.height + pad * 2
        let screen = metrics.screenFrame
        let topEdge: CGFloat
        if settings.overMenuBar {
            topEdge = screen.maxY
        } else {
            topEdge = screen.maxY - metrics.menuBarHeight
        }
        let originX = screen.midX - width / 2
        let originY = topEdge - height + pad
        return NSRect(x: originX, y: originY, width: width, height: height)
    }

    private func applyFrame(display: Bool) {
        guard panel != nil else { return }
        let size = CGSize(width: max(springW.value, 1), height: max(springH.value, 1))
        let frame = windowFrame(forContent: size)
        panel.setFrame(frame, display: display)
        updateHoverRect(forContent: size)
    }

    /// Only the visible surface counts as hovering. The island sits in a window
    /// that is `shadowPadding` larger on every side, so the hover region is the
    /// surface inset from that padding, and it follows the spring as it grows.
    private func updateHoverRect(forContent size: CGSize) {
        let pad = Self.shadowPadding
        tracking?.hoverRect = NSRect(x: pad, y: pad, width: size.width, height: size.height)
    }

    // MARK: Modes

    func expand(mode: NotchMode? = nil, reason: ExpandReason = .click) {
        collapseItem?.cancel()
        // An implicit expand (hover, click) never overrides a panel that is already
        // open, so the timer sheet and the player are not swapped out from under you.
        if mode == nil, env.ui.mode != .collapsed { return }
        let resolved: NotchMode
        if let mode {
            resolved = mode
        } else if let mediaMode = preferredExpandedMode(reason: reason) {
            resolved = mediaMode
        } else {
            resolved = .wings
        }
        guard resolved != env.ui.mode else { return }

        env.ui.mode = resolved
        env.media.setPollingActive(true)
        env.weather.refresh()
        retarget(animated: true)
    }

    enum ExpandReason { case hover, click, hotKey, drop }

    private func preferredExpandedMode(reason: ExpandReason) -> NotchMode? {
        switch reason {
        case .drop:
            return .shelf
        case .hover:
            if env.settings.musicFocusOnHover, env.media.isPlaying, !musicHoverPaused {
                return .music
            }
            return .wings
        default:
            return .wings
        }
    }

    func collapse(animated: Bool = true) {
        guard env.ui.mode != .collapsed else { return }
        musicHoverPaused = false
        env.ui.mode = .collapsed
        env.media.setPollingActive(false)
        retarget(animated: animated)
    }

    func toggle() {
        if env.ui.mode == .collapsed {
            expand(mode: nil, reason: .click)
        } else {
            collapse()
        }
    }

    func toggleFromHotKey() {
        if env.ui.mode == .collapsed {
            expand(mode: .wings, reason: .hotKey)
        } else {
            collapse()
        }
    }

    func showMusicFocus() {
        musicHoverPaused = false
        expand(mode: .music, reason: .click)
    }

    func showWings() {
        musicHoverPaused = true
        expand(mode: .wings, reason: .click)
    }

    func showShelf() {
        expand(mode: .shelf, reason: .drop)
    }

    func showTimerSetup() {
        expand(mode: .timer, reason: .click)
    }

    private func retarget(animated: Bool) {
        let target = contentSize(for: env.ui.mode)
        let reduceMotion = env.settings.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        if !animated || reduceMotion {
            springW.value = target.width
            springW.target = target.width
            springW.velocity = 0
            springH.value = target.height
            springH.target = target.height
            springH.velocity = 0
            applyFrame(display: true)
            return
        }

        springW.target = target.width
        springH.target = target.height
        startAnimationLoop()
    }

    func refreshGeometry() {
        env.ui.metrics = NotchMetrics.current(settings: env.settings)
        let target = contentSize(for: env.ui.mode)
        springW.target = target.width
        springH.target = target.height
        applyFrame(display: true)
        startAnimationLoop()
    }

    private func startAnimationLoop() {
        guard animationTimer == nil else { return }
        let timer = Timer(timeInterval: TimeInterval(tickInterval), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    private func tick() {
        let response = CGFloat(env.settings.springResponse)
        let damping = CGFloat(env.settings.springDamping)
        springW.step(dt: tickInterval, response: response, damping: damping)
        springH.step(dt: tickInterval, response: response, damping: damping)
        applyFrame(display: true)

        if springW.isSettled && springH.isSettled {
            animationTimer?.invalidate()
            animationTimer = nil
            applyFrame(display: true)
        }
    }

    // MARK: Hover

    private func handleHoverEnter() {
        guard !DebugSnapshot.isRequested else { return }
        env.ui.hovered = true
        collapseItem?.cancel()
        guard env.ui.mode == .collapsed else { return }
        guard env.settings.expandOnHover else { return }
        expand(mode: nil, reason: .hover)
    }

    private func handleHoverExit() {
        guard !DebugSnapshot.isRequested else { return }
        env.ui.hovered = false
        guard env.settings.expandOnHover else { return }
        scheduleCollapse()
    }

    /// The island's rectangle in screen coordinates, which is what hovering and
    /// the close delay go by — not the larger window that holds its shadow.
    private var islandFrameOnScreen: NSRect {
        guard let tracking, panel != nil else { return .zero }
        return panel.convertToScreen(tracking.convert(tracking.hoverRect, to: nil))
    }

    private func scheduleCollapse() {
        collapseItem?.cancel()
        let delay = max(0.05, env.settings.autoCollapseDelay)
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if !self.islandFrameOnScreen.contains(NSEvent.mouseLocation) {
                    self.collapse()
                }
            }
        }
        collapseItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func collapseIfClickOutside() {
        guard !DebugSnapshot.isRequested else { return }
        guard env.ui.mode != .collapsed else { return }
        guard !env.ui.draggingFileOverNotch else { return }
        if !panel.frame.contains(NSEvent.mouseLocation) {
            collapse()
        }
    }

    // MARK: HUD

    func showHUD(_ payload: HUDPayload) {
        guard env.settings.hudEnabled else { return }
        hudHideItem?.cancel()
        env.ui.hud = payload
        withAnimation(.easeOut(duration: 0.16)) {
            env.ui.hudVisible = true
        }
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                withAnimation(.easeIn(duration: 0.25)) {
                    self.env.ui.hudVisible = false
                }
                try? await Task.sleep(nanoseconds: 260_000_000)
                if !self.env.ui.hudVisible { self.env.ui.hud = nil }
            }
        }
        hudHideItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35, execute: item)
    }

    // MARK: Screens / visibility

    private func handleScreenChange() {
        env.ui.metrics = NotchMetrics.current(settings: env.settings)
        retarget(animated: false)
        updateVisibility()
    }

        func updateVisibility() {
        guard panel != nil else { return }
        let shouldHide = env.settings.hideInFullscreen && !env.ui.hovered && Self.isFullScreenActive(metrics: env.ui.metrics)
        if shouldHide {
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    /// A window covering the whole screen at the normal layer is a full-screen app.
    /// This avoids treating an auto-hidden menu bar as full screen.
    static func isFullScreenActive(metrics: NotchMetrics) -> Bool {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else { return false }

        let screen = metrics.screenFrame
        guard screen.width > 0 else { return false }

        for info in list {
            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            if owner == "Soffit" || owner == "Window Server" || owner == "Dock" { continue }
            let layer = info[kCGWindowLayer as String] as? Int ?? -1
            guard layer == 0 else { continue }
            guard let bounds = info[kCGWindowBounds as String] as? [String: Any] else { continue }
            let width = (bounds["Width"] as? NSNumber)?.doubleValue ?? 0
            let height = (bounds["Height"] as? NSNumber)?.doubleValue ?? 0
            if width >= screen.width - 2, height >= screen.height - 2 {
                return true
            }
        }
        return false
    }

    // MARK: Media hooks

    func mediaPlaybackStateChanged(isPlaying: Bool) {
        if isPlaying, env.ui.mode == .collapsed, !env.settings.musicFocusOnHover {
            return
        }
        retarget(animated: true)
    }

    func contentSizeForCurrentMode() -> CGSize {
        contentSize(for: env.ui.mode)
    }

    var windowNumber: Int { panel.windowNumber }

    func snapshot(named name: String) {
        _ = DebugSnapshot.captureWindow(number: panel.windowNumber, named: name)
    }

    func bringForward() {
        panel.orderFrontRegardless()
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let hotKeyHandler { RemoveEventHandler(hotKeyHandler) }
        eventMonitors.forEach { NSEvent.removeMonitor($0) }
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }
}
