import Foundation
import SwiftUI
import Combine

enum Paths {
    /// The app shipped as Notchy before the rename; its folder is adopted on
    /// the first launch so widgets, notes, artwork and lyrics survive.
    private static let legacyName = "Notchy"

    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Soffit", isDirectory: true)
    }

    static var settings: URL { supportDirectory.appendingPathComponent("settings.json") }
    static var presets: URL { supportDirectory.appendingPathComponent("presets.json") }
    static var notes: URL { supportDirectory.appendingPathComponent("notes.json") }
    static var artworkCache: URL { supportDirectory.appendingPathComponent("artwork", isDirectory: true) }
    static var lyricsCache: URL { supportDirectory.appendingPathComponent("lyrics", isDirectory: true) }

    static func adoptLegacyDirectoryIfNeeded() {
        let manager = FileManager.default
        let destination = supportDirectory
        guard !manager.fileExists(atPath: destination.path) else { return }
        let legacy = destination.deletingLastPathComponent()
            .appendingPathComponent(legacyName, isDirectory: true)
        guard manager.fileExists(atPath: legacy.path) else { return }
        try? manager.moveItem(at: legacy, to: destination)
    }

    static func ensure() {
        for directory in [supportDirectory, artworkCache, lyricsCache] {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: NotchSettings {
        didSet {
            guard settings != oldValue else { return }
            scheduleSave()
        }
    }

    @Published var presets: [NotchPreset] = []

    private var saveTask: Task<Void, Never>?

    init() {
        Paths.adoptLegacyDirectoryIfNeeded()
        Paths.ensure()
        if let data = try? Data(contentsOf: Paths.settings),
           let decoded = try? JSONDecoder.soffit.decode(NotchSettings.self, from: data) {
            settings = decoded
        } else {
            settings = .default
        }
        migrateLayoutIfNeeded()
        loadPresets()
    }

    /// The 1.1 build ships tighter chips, so a bar saved against the old
    /// defaults would leave wide empty gutters.
    private func migrateLayoutIfNeeded() {
        let key = "soffit.layoutMigration"
        guard UserDefaults.standard.integer(forKey: key) < 1 else { return }
        var updated = settings
        updated.expandedWidth = NotchSettings.default.expandedWidth
        updated.expandedHeight = NotchSettings.default.expandedHeight
        settings = updated
        saveNow()
        UserDefaults.standard.set(1, forKey: key)
    }

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.saveNow()
        }
    }

    func saveNow() {
        do {
            let data = try JSONEncoder.soffit.encode(settings)
            try data.write(to: Paths.settings, options: .atomic)
        } catch {
            NSLog("Soffit: could not save settings — \(error.localizedDescription)")
        }
    }

    // MARK: Presets

    func loadPresets() {
        if let data = try? Data(contentsOf: Paths.presets),
           let decoded = try? JSONDecoder.soffit.decode([NotchPreset].self, from: data) {
            presets = decoded
        }
    }

    func savePresets() {
        do {
            let data = try JSONEncoder.soffit.encode(presets)
            try data.write(to: Paths.presets, options: .atomic)
        } catch {
            NSLog("Soffit: could not save presets — \(error.localizedDescription)")
        }
    }

    @discardableResult
    func savePreset(named name: String) -> NotchPreset {
        let preset = NotchPreset(name: name.isEmpty ? "Preset \(presets.count + 1)" : name, settings: settings)
        presets.append(preset)
        savePresets()
        return preset
    }

    func apply(_ preset: NotchPreset) {
        settings = preset.settings
    }

    func delete(_ preset: NotchPreset) {
        presets.removeAll { $0.id == preset.id }
        savePresets()
    }

    func resetToDefaults() {
        settings = .default
    }

    func exportPresets() -> Data? {
        try? JSONEncoder.soffit.encode(presets)
    }

    func importPresets(from data: Data) {
        guard let decoded = try? JSONDecoder.soffit.decode([NotchPreset].self, from: data) else { return }
        presets.append(contentsOf: decoded)
        savePresets()
    }
}

extension JSONEncoder {
    static var soffit: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var soffit: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
