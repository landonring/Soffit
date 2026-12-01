import Foundation
import AppKit
import Combine

// MARK: - Model

struct NowPlaying: Equatable {
    enum Source: String {
        case spotify
        case music
        case system
        case audiobook

        var displayName: String {
            switch self {
            case .spotify: return "Spotify"
            case .music: return "Music"
            case .system: return "Now Playing"
            case .audiobook: return "Audiobook"
            }
        }
    }

    var source: Source
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval
    var position: TimeInterval
    var isPlaying: Bool
    var artworkURL: String?
    var artworkData: Data?
    var trackID: String
    var sampledAt: Date = Date()
    var isAudiobook: Bool = false
    var chapter: String?

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, currentPosition / duration))
    }

    var currentPosition: TimeInterval {
        guard isPlaying else { return min(position, duration) }
        let drift = Date().timeIntervalSince(sampledAt)
        return min(duration, position + drift)
    }

    var identity: String { "\(source.rawValue)|\(trackID)|\(title)|\(artist)" }
}

enum MediaCommand: Equatable {
    case toggle
    case next
    case previous
    case skipForward(TimeInterval)
    case skipBackward(TimeInterval)
}

// MARK: - AppleScript

enum AppleScriptRunner {
    /// One serial queue keeps AppleScript off the main thread while still
    /// executing inside Soffit, so macOS attributes the Automation grant to
    /// Soffit instead of to a helper process.
    private static let queue = DispatchQueue(label: "com.landonring.soffit.applescript")

    private final class ResumeOnce: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false

        func resume(_ continuation: CheckedContinuation<(String?, Int?), Never>, _ value: (String?, Int?)) {
            lock.lock()
            let shouldResume = !done
            if shouldResume { done = true }
            lock.unlock()
            if shouldResume { continuation.resume(returning: value) }
        }
    }

    static func run(_ script: String) async -> String? {
        await runDetailed(script, timeout: 20).output
    }

    /// `error` is the AppleScript error number, or -1 when the call did not
    /// answer in time (a stuck TCC request must never freeze the UI).
    static func runDetailed(_ script: String, timeout: TimeInterval) async -> (output: String?, error: Int?) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(String?, Int?), Never>) in
            let once = ResumeOnce()
            queue.async {
                guard let compiled = NSAppleScript(source: script) else {
                    once.resume(continuation, (nil, -1))
                    return
                }
                var error: NSDictionary?
                let result = compiled.executeAndReturnError(&error)
                let code = error?[NSAppleScript.errorNumber] as? Int
                if let code, code != -1743, code != -1728, code != -600 {
                    NSLog("Soffit: AppleScript failed — \(code)")
                }
                once.resume(continuation, (result.stringValue, code))
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                once.resume(continuation, (nil, -1))
            }
        }
    }
}

// MARK: - Providers

protocol MediaProvider: AnyObject {
    var source: NowPlaying.Source { get }
    var bundleIdentifier: String { get }
    func isRunning() -> Bool
    func fetch(artworkCache: ArtworkStore) async -> NowPlaying?
    func send(_ command: MediaCommand) async
    func seek(to time: TimeInterval) async
}

final class SpotifyProvider: MediaProvider {
    let source: NowPlaying.Source = .spotify
    let bundleIdentifier = "com.spotify.client"

    func isRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    func fetch(artworkCache: ArtworkStore) async -> NowPlaying? {
        guard isRunning() else { return nil }
        let script = """
        tell application "Spotify"
            set theState to player state as string
            if theState is "stopped" then return ""
            set theTrack to current track
            set separator to (ASCII character 31)
            set artURL to ""
            try
                set artURL to artwork url of theTrack
            end try
            return theState & separator & (name of theTrack) & separator & (artist of theTrack) & separator & (album of theTrack) & separator & (duration of theTrack as string) & separator & (player position as string) & separator & artURL & separator & (id of theTrack)
        end tell
        """
        guard let output = await AppleScriptRunner.run(script)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !output.isEmpty else { return nil }

        let parts = output.components(separatedBy: "\u{1F}")
        guard parts.count >= 8 else { return nil }

        let state = parts[0]
        let durationMS = Double(parts[4]) ?? 0
        let position = Double(parts[5]) ?? 0
        let artwork = parts[6].trimmingCharacters(in: .whitespacesAndNewlines)
        let trackID = parts[7]

        return NowPlaying(
            source: .spotify,
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            duration: durationMS / 1000,
            position: position,
            isPlaying: state == "playing",
            artworkURL: artwork.hasPrefix("http") ? artwork : nil,
            artworkData: nil,
            trackID: trackID,
            sampledAt: Date()
        )
    }

    func send(_ command: MediaCommand) async {
        let statement: String
        switch command {
        case .toggle: statement = "playpause"
        case .next: statement = "next track"
        case .previous: statement = "previous track"
        case .skipForward: statement = "set player position to player position + 15"
        case .skipBackward: statement = "set player position to player position - 15"
        }
        _ = await AppleScriptRunner.run("tell application \"Spotify\" to \(statement)")
    }

    func seek(to time: TimeInterval) async {
        _ = await AppleScriptRunner.run("tell application \"Spotify\" to set player position to \(time)")
    }
}

final class MusicProvider: MediaProvider {
    let source: NowPlaying.Source = .music
    let bundleIdentifier = "com.apple.Music"

    private var cachedArtworkID: String?

    func isRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    func fetch(artworkCache: ArtworkStore) async -> NowPlaying? {
        guard isRunning() else { return nil }
        let artPath = artworkCache.temporaryArtworkPath()
        let script = """
        tell application "Music"
            set theState to player state as string
            if theState is "stopped" then return ""
            set theTrack to current track
            set separator to (ASCII character 31)
            set outputLine to theState & separator & (name of theTrack) & separator & (artist of theTrack) & separator & (album of theTrack) & separator & (duration of theTrack as string) & separator & (player position as string) & separator & (persistent ID of theTrack)
            try
                set artworkItem to artwork 1 of theTrack
                set rawArt to data of artworkItem
                set fileRef to (open for access POSIX file "\(artPath)" with write permission)
                set eof fileRef to 0
                write rawArt to fileRef
                close access fileRef
                set outputLine to outputLine & separator & "art"
            on error
                set outputLine to outputLine & separator & ""
            end try
            return outputLine
        end tell
        """
        guard let output = await AppleScriptRunner.run(script)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !output.isEmpty else { return nil }

        let parts = output.components(separatedBy: "\u{1F}")
        guard parts.count >= 7 else { return nil }

        let trackID = parts[6]
        var artworkData: Data?
        if parts.count >= 8, parts[7] == "art" {
            artworkData = try? Data(contentsOf: URL(fileURLWithPath: artPath))
            if let data = artworkData, data.isEmpty { artworkData = nil }
        }
        try? FileManager.default.removeItem(atPath: artPath)

        return NowPlaying(
            source: .music,
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            duration: Double(parts[4]) ?? 0,
            position: Double(parts[5]) ?? 0,
            isPlaying: parts[0] == "playing",
            artworkURL: nil,
            artworkData: artworkData,
            trackID: trackID,
            sampledAt: Date()
        )
    }

    func send(_ command: MediaCommand) async {
        let statement: String
        switch command {
        case .toggle: statement = "playpause"
        case .next: statement = "next track"
        case .previous: statement = "previous track"
        case .skipForward: statement = "set player position to player position + 15"
        case .skipBackward: statement = "set player position to player position - 15"
        }
        _ = await AppleScriptRunner.run("tell application \"Music\" to \(statement)")
    }

    func seek(to time: TimeInterval) async {
        _ = await AppleScriptRunner.run("tell application \"Music\" to set player position to \(time)")
    }
}

// MARK: - Artwork

@MainActor
final class ArtworkStore {
    private var cache: [String: NSImage] = [:]
    private var inFlight: Set<String> = []

    nonisolated func temporaryArtworkPath() -> String {
        Paths.ensure()
        return Paths.artworkCache.appendingPathComponent("music-art-\(UUID().uuidString).bin").path
    }

    func image(for track: NowPlaying) -> NSImage? {
        if let data = track.artworkData, let image = NSImage(data: data) {
            return downscale(image)
        }
        guard let urlString = track.artworkURL, let key = cacheKey(for: urlString) else { return nil }
        return cache[key]
    }

    func refresh(for track: NowPlaying) {
        guard let urlString = track.artworkURL else { return }
        guard let key = cacheKey(for: urlString) else { return }
        if cache[key] != nil || inFlight.contains(key) { return }

        if let diskImage = loadFromDisk(key: key) {
            cache[key] = diskImage
            return
        }

        inFlight.insert(key)
        guard let url = URL(string: urlString) else { return }
        Task {
            defer { Task { @MainActor in self.inFlight.remove(key) } }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard let image = NSImage(data: data) else { return }
                let scaled = await MainActor.run { self.downscale(image) }
                await MainActor.run {
                    self.cache[key] = scaled
                    self.saveToDisk(image: scaled, key: key)
                }
            } catch {
                // Artwork is optional.
            }
        }
    }

    private func cacheKey(for url: String) -> String? {
        let sanitized = url.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? url
        return String(sanitized.suffix(120))
    }

    private func diskURL(key: String) -> URL {
        Paths.artworkCache.appendingPathComponent("\(key).png")
    }

    private func loadFromDisk(key: String) -> NSImage? {
        NSImage(contentsOf: diskURL(key: key))
    }

    private func saveToDisk(image: NSImage, key: String) {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: diskURL(key: key))
    }

    private func downscale(_ image: NSImage, maxDimension: CGFloat = 420) -> NSImage {
        let size = image.size
        guard size.width > maxDimension || size.height > maxDimension else { return image }
        let ratio = min(maxDimension / size.width, maxDimension / size.height)
        let newSize = NSSize(width: size.width * ratio, height: size.height * ratio)
        let result = NSImage(size: newSize)
        result.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: newSize))
        result.unlockFocus()
        return result
    }
}

// MARK: - Lyrics

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    var time: TimeInterval
    var text: String
    var words: [LyricWord] = []

    static func == (lhs: LyricLine, rhs: LyricLine) -> Bool {
        lhs.time == rhs.time && lhs.text == rhs.text
    }
}

struct LyricWord: Equatable {
    var time: TimeInterval
    var text: String
}

enum LyricsState: Equatable {
    case idle
    case loading
    case available([LyricLine], plain: Bool)
    case instrumental
    case unavailable
}

enum LRCParser {
    static func parse(_ lrc: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        // Supports [mm:ss.xx] and word-level <mm:ss.xx>
        let rawLines = lrc.components(separatedBy: .newlines)
        for raw in rawLines {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            var times: [TimeInterval] = []
            var remainder = trimmed

            while remainder.hasPrefix("["),
                  let close = remainder.firstIndex(of: "]") {
                let stamp = String(remainder[remainder.index(after: remainder.startIndex)..<close])
                if let time = parseTimestamp(stamp) {
                    times.append(time)
                }
                remainder = String(remainder[remainder.index(after: close)...])
            }

            guard !times.isEmpty else { continue }

            var text = remainder
            var words: [LyricWord] = []
            if text.contains("<") {
                var cleaned = ""
                var index = text.startIndex
                while index < text.endIndex {
                    let character = text[index]
                    if character == "<", let close = text[index...].firstIndex(of: ">") {
                        let stamp = String(text[text.index(after: index)..<close])
                        if let time = parseTimestamp(stamp) {
                            words.append(LyricWord(time: time, text: ""))
                        }
                        index = text.index(after: close)
                    } else {
                        cleaned.append(character)
                        if !words.isEmpty {
                            words[words.count - 1].text.append(character)
                        }
                        index = text.index(after: index)
                    }
                }
                text = cleaned
            }

            for time in times {
                lines.append(LyricLine(time: time, text: text, words: words))
            }
        }

        return lines.sorted { $0.time < $1.time }
    }

    private static func parseTimestamp(_ raw: String) -> TimeInterval? {
        let parts = raw.replacingOccurrences(of: ",", with: ".").components(separatedBy: ":")
        guard parts.count >= 2 else { return nil }
        let minutes = Double(parts[0]) ?? 0
        let seconds = Double(parts[1]) ?? 0
        return minutes * 60 + seconds
    }
}

@MainActor
final class LyricsService: ObservableObject {
    @Published private(set) var state: LyricsState = .idle
    @Published private(set) var currentIndex: Int = -1

    private var currentIdentity: String?
    private var lines: [LyricLine] = []

    func lineIndex(at position: TimeInterval) -> Int {
        guard !lines.isEmpty else { return -1 }
        var result = -1
        for (index, line) in lines.enumerated() where line.time <= position + 0.12 {
            result = index
        }
        return result
    }

    func update(position: TimeInterval) {
        guard case .available(let lines, _) = state else { return }
        self.lines = lines
        let index = lineIndex(at: position)
        if index != currentIndex {
            currentIndex = index
        }
    }

    func load(for track: NowPlaying) {
        guard track.identity != currentIdentity else { return }
        currentIdentity = track.identity
        lines = []
        currentIndex = -1
        state = .loading

        let artist = track.artist
        let title = track.title
        let album = track.album
        let duration = Int(track.duration.rounded())
        let identity = track.identity

        Task { @MainActor in
            if let cached = self.cachedLyrics(identity: identity) {
                self.apply(cached, identity: identity)
                return
            }

            var components = URLComponents(string: "https://lrclib.net/api/get")
            components?.queryItems = [
                URLQueryItem(name: "artist_name", value: artist),
                URLQueryItem(name: "track_name", value: title),
                URLQueryItem(name: "album_name", value: album),
                URLQueryItem(name: "duration", value: String(duration))
            ]

            if let result = await self.fetch(components?.url) {
                self.cache(result, identity: identity)
                self.apply(result, identity: identity)
                return
            }

            // Fallback: search by title and artist, then take the closest duration.
            var searchComponents = URLComponents(string: "https://lrclib.net/api/search")
            searchComponents?.queryItems = [
                URLQueryItem(name: "track_name", value: title),
                URLQueryItem(name: "artist_name", value: artist)
            ]
            if let results = await self.search(searchComponents?.url),
               let best = self.bestMatch(results, duration: TimeInterval(duration)) {
                self.cache(best, identity: identity)
                self.apply(best, identity: identity)
            } else {
                self.state = .unavailable
            }
        }
    }

    func clear() {
        currentIdentity = nil
        lines = []
        currentIndex = -1
        state = .idle
    }

    func injectDemo(_ demo: [(TimeInterval, String)]) {
        let lines = demo.map { LyricLine(time: $0.0, text: $0.1) }
        self.lines = lines
        currentIndex = 0
        state = .available(lines, plain: false)
        currentIdentity = "demo"
    }

    private struct LRCLIBResponse: Decodable {
        var syncedLyrics: String?
        var plainLyrics: String?
        var instrumental: Bool?
    }

    private func apply(_ response: LRCLIBResponse, identity: String) {
        guard identity == currentIdentity else { return }
        if response.instrumental == true {
            state = .instrumental
            return
        }
        if let synced = response.syncedLyrics, !synced.isEmpty {
            let parsed = LRCParser.parse(synced)
            if parsed.isEmpty {
                state = .unavailable
            } else {
                lines = parsed
                state = .available(parsed, plain: false)
            }
            return
        }
        if let plain = response.plainLyrics, !plain.isEmpty {
            let stub = plain
                .components(separatedBy: .newlines)
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .enumerated()
                .map { index, text in LyricLine(time: Double(index), text: text) }
            lines = stub
            state = .available(stub, plain: true)
            return
        }
        state = .unavailable
    }

    private func fetch(_ url: URL?) async -> LRCLIBResponse? {
        guard let url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("Soffit/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try? JSONDecoder().decode(LRCLIBResponse.self, from: data)
        } catch {
            return nil
        }
    }

    private func search(_ url: URL?) async -> [LRCLIBResponse]? {
        guard let url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("Soffit/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        struct SearchItem: Decodable {
            var duration: Double?
            var syncedLyrics: String?
            var plainLyrics: String?
            var instrumental: Bool?
        }
        guard let items = try? JSONDecoder().decode([SearchItem].self, from: data) else { return nil }
        return items.map {
            LRCLIBResponse(syncedLyrics: $0.syncedLyrics, plainLyrics: $0.plainLyrics, instrumental: $0.instrumental)
        }
    }

    private func bestMatch(_ responses: [LRCLIBResponse], duration: TimeInterval) -> LRCLIBResponse? {
        responses.first { $0.syncedLyrics?.isEmpty == false }
            ?? responses.first { $0.plainLyrics?.isEmpty == false }
    }

    // MARK: Cache

    private func cacheURL(identity: String) -> URL {
        Paths.ensure()
        let safe = identity.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "-" }.joined()
        return Paths.lyricsCache.appendingPathComponent("\(String(safe.prefix(80))).json")
    }

    private func cachedLyrics(identity: String) -> LRCLIBResponse? {
        guard let data = try? Data(contentsOf: cacheURL(identity: identity)) else { return nil }
        return try? JSONDecoder().decode(LRCLIBResponse.self, from: data)
    }

    private func cache(_ response: LRCLIBResponse, identity: String) {
        struct CacheRecord: Encodable {
            var syncedLyrics: String?
            var plainLyrics: String?
            var instrumental: Bool?
        }
        let record = CacheRecord(
            syncedLyrics: response.syncedLyrics,
            plainLyrics: response.plainLyrics,
            instrumental: response.instrumental
        )
        guard let data = try? JSONEncoder().encode(record) else { return }
        try? data.write(to: cacheURL(identity: identity))
    }
}

// MARK: - Service

@MainActor
final class MediaService: ObservableObject {
    @Published private(set) var nowPlaying: NowPlaying?
    @Published private(set) var artwork: NSImage?
    let lyrics = LyricsService()
    let artworkStore = ArtworkStore()

    private let providers: [MediaProvider] = [SpotifyProvider(), MusicProvider()]
    private var pollTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var lastIdentity: String?
    private var pollingFast = true
    private var isRefreshing = false
    private var lastArtworkIdentity: String?
    private var lastActivity: [NowPlaying.Source: Date] = [:]

    var isPlaying: Bool { nowPlaying?.isPlaying ?? false }
    var currentPosition: TimeInterval { nowPlaying?.currentPosition ?? 0 }

    private var started = false
    private var disabled: Bool {
        ProcessInfo.processInfo.environment["SOFFIT_NO_MEDIA"] != nil
    }

    init() {
        installObservers()
    }

    /// Media is only queried once the notch has been opened at least once, so
    /// launch never surprises anyone with an Automation prompt.
    func start() {
        guard !started, !disabled else { return }
        started = true
        if ProcessInfo.processInfo.environment["SOFFIT_DEMO"] != nil {
            loadDemo()
            return
        }
        restartPolling()
        Task { await refresh() }
    }

    /// Fast polling while the notch is open, slow polling while it is closed,
    /// and nothing at all before the first open.
    func setPollingActive(_ active: Bool) {
        guard !disabled else { return }
        // Demo captures keep the scripted track instead of reading a real player.
        guard ProcessInfo.processInfo.environment["SOFFIT_DEMO"] == nil else {
            if active { start() }
            return
        }
        if active { start() }
        guard started else { return }
        pollingFast = active
        restartPolling()
        if active { Task { await refresh() } }
    }

    private func installObservers() {
        let distributed = DistributedNotificationCenter.default()
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            let token = distributed.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.started else { return }
                    self.pollingFast = true
                    self.restartPolling()
                    await self.refresh()
                }
            }
            observers.append(token)
        }

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let token = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundleID = app.bundleIdentifier,
                      bundleID == "com.spotify.client" || bundleID == "com.apple.Music" else { return }
                Task { @MainActor in
                    guard let self, self.started else { return }
                    self.lastIdentity = nil
                    self.lastArtworkIdentity = nil
                    self.pollingFast = true
                    self.restartPolling()
                    await self.refresh()
                }
            }
            observers.append(token)
        }
    }

    // MARK: Demo

    private func loadDemo() {
        let demo = NowPlaying(
            source: .spotify,
            title: "The Less I Know the Better",
            artist: "Tame Impala",
            album: "Currents",
            duration: 216,
            position: 63,
            isPlaying: true,
            artworkURL: nil,
            artworkData: nil,
            trackID: "demo-track",
            sampledAt: Date()
        )
        nowPlaying = demo
        artwork = Self.demoArtwork()
        lyrics.load(for: demo)
        lyrics.injectDemo(
            [
                (0, "Someone said they left together"),
                (9, "I ran out the door to get her"),
                (16, "She was holding hands with Trevor"),
                (23, "Not the greatest feeling ever"),
                (31, "Said, \"Pull yourself together\""),
                (38, "You should try your luck with Heather"),
                (45, "And I heard they slept together"),
                (53, "Oh, the less I know the better"),
                (61, "The less I know the better"),
                (78, "She was holding hands with Trevor"),
                (86, "Not the greatest feeling ever"),
                (94, "Oh, the less I know the better")
            ]
        )
    }

    static func demoArtwork() -> NSImage {
        let size = NSSize(width: 420, height: 420)
        let image = NSImage(size: size)
        image.lockFocus()
        if let ctx = NSGraphicsContext.current?.cgContext {
            let colors = [
                NSColor(srgbRed: 0.98, green: 0.42, blue: 0.36, alpha: 1).cgColor,
                NSColor(srgbRed: 0.55, green: 0.31, blue: 0.86, alpha: 1).cgColor,
                NSColor(srgbRed: 0.09, green: 0.13, blue: 0.30, alpha: 1).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: size.height),
                    end: CGPoint(x: size.width, y: 0),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
        }
        image.unlockFocus()
        return image
    }

    private func restartPolling() {
        // The demo track must not be replaced by a real player during captures.
        guard ProcessInfo.processInfo.environment["SOFFIT_DEMO"] == nil else { return }
        pollTimer?.invalidate()
        let interval: TimeInterval = pollingFast ? 1.1 : 4.5
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    func refresh() async {
        // Demo captures are scripted; never replace them with a real player.
        guard ProcessInfo.processInfo.environment["SOFFIT_DEMO"] == nil else { return }
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var snapshots: [(NowPlaying, Bool)] = []
        for provider in providers {
            if let snapshot = await provider.fetch(artworkCache: artworkStore) {
                snapshots.append((snapshot, provider.isRunning()))
                lastActivity[snapshot.source] = snapshot.isPlaying ? Date() : lastActivity[snapshot.source]
            }
        }

        let chosen: NowPlaying?
        if let playing = snapshots.first(where: { $0.0.isPlaying })?.0 {
            chosen = playing
        } else if let paused = snapshots.max(by: { ($0.0.sampledAt) < ($1.0.sampledAt) })?.0 {
            chosen = paused
        } else {
            chosen = nil
        }

        if let chosen {
            if chosen.identity != lastIdentity {
                lastIdentity = chosen.identity
                lyrics.load(for: chosen)
            }
            lyrics.update(position: chosen.currentPosition)
            if chosen.identity != lastArtworkIdentity {
                lastArtworkIdentity = chosen.identity
                artworkStore.refresh(for: chosen)
            }
            artwork = artworkStore.image(for: chosen)
            nowPlaying = chosen
            NotificationCenter.default.post(
                name: .soffitAutomationGranted,
                object: chosen.source == .spotify ? "automation.spotify" : "automation.music"
            )
        } else {
            if nowPlaying != nil {
                nowPlaying = nil
                artwork = nil
                lyrics.clear()
                lastIdentity = nil
                lastArtworkIdentity = nil
            }
        }
    }

    // MARK: Transport

    func send(_ command: MediaCommand) {
        guard let source = nowPlaying?.source else { return }
        if command == .toggle {
            // Optimistic UI: show the intended state right away.
            if var current = nowPlaying {
                current.isPlaying.toggle()
                current.sampledAt = Date()
                nowPlaying = current
            }
        }
        Task {
            if let provider = providers.first(where: { $0.source == source }) {
                await provider.send(command)
            } else {
                // Audiobooks and anything else published to the system: use media keys.
                MediaKeySender.send(command)
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
            await refresh()
        }
    }

    func seek(to time: TimeInterval) {
        guard let source = nowPlaying?.source else { return }
        if var current = nowPlaying {
            current.position = time
            current.sampledAt = Date()
            nowPlaying = current
        }
        Task {
            if let provider = providers.first(where: { $0.source == source }) {
                await provider.seek(to: time)
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
            await refresh()
        }
    }
}

enum MediaKeySender {
    static func send(_ command: MediaCommand) {
        let key: Int32
        switch command {
        case .toggle: key = 16   // NX_KEYTYPE_PLAY
        case .next: key = 17     // NX_KEYTYPE_NEXT
        case .previous: key = 18 // NX_KEYTYPE_PREVIOUS
        case .skipForward, .skipBackward: key = 16
        }
        post(key)
    }

    private static func post(_ key: Int32) {
        for isDown in [true, false] {
            let flags = isDown ? 0xA00 : 0xB00
            let data1 = (Int(key) << 16) | (flags << 8)
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )
            event?.cgEvent?.post(tap: CGEventTapLocation.cghidEventTap)
        }
    }
}
