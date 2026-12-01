import Foundation
import AppKit
import EventKit
import CoreLocation
import Combine

// MARK: - Calendar

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var calendarColor: NSColor
    var location: String?

    var isNow: Bool { start <= Date() && end >= Date() }
    var minutesUntil: Int { Int(start.timeIntervalSinceNow / 60) }
}

@MainActor
final class CalendarService: ObservableObject {
    @Published private(set) var events: [CalendarEvent] = []
    @Published private(set) var authorized = false
    @Published private(set) var lastError: String?

    private let store = EKEventStore()
    private var timer: Timer?

    var nextEvent: CalendarEvent? {
        events.first { $0.end > Date() }
    }

    var todayEvents: [CalendarEvent] {
        events.filter { $0.start.isSameDay(as: Date()) }
    }

    init() {
        checkAuthorization()
        reload()
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
    }

    func checkAuthorization() {
        let status = EKEventStore.authorizationStatus(for: .event)
        authorized = status == .fullAccess || status == .authorized
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] granted, error in
            Task { @MainActor in
                guard let self else { return }
                self.authorized = granted
                self.lastError = error?.localizedDescription
                self.reload()
            }
        }
    }

    func reload() {
        checkAuthorization()
        guard authorized else {
            events = []
            return
        }
        let start = Calendar.current.startOfDay(for: Date())
        guard let end = Calendar.current.date(byAdding: .day, value: 7, to: start) else { return }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let found = store.events(matching: predicate)
        events = found
            .map { event in
                CalendarEvent(
                    id: event.eventIdentifier ?? UUID().uuidString,
                    title: event.title ?? "Untitled",
                    start: event.startDate,
                    end: event.endDate,
                    isAllDay: event.isAllDay,
                    calendarColor: event.calendar?.color ?? .systemBlue,
                    location: event.location
                )
            }
            .sorted { $0.start < $1.start }
    }
}

// MARK: - Reminders

struct ReminderItem: Identifiable, Equatable {
    let id: String
    var title: String
    var due: Date?
    var listColor: NSColor
    var isOverdue: Bool { (due ?? .distantFuture) < Date() }
}

@MainActor
final class RemindersService: ObservableObject {
    @Published private(set) var items: [ReminderItem] = []
    @Published private(set) var authorized = false

    private let store = EKEventStore()
    private var timer: Timer?

    init() {
        checkAuthorization()
        reload()
        let timer = Timer(timeInterval: 90, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func checkAuthorization() {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        authorized = status == .fullAccess || status == .authorized
    }

    func requestAccess() {
        store.requestFullAccessToReminders { [weak self] granted, _ in
            Task { @MainActor in
                self?.authorized = granted
                self?.reload()
            }
        }
    }

    func reload() {
        checkAuthorization()
        guard authorized else {
            items = []
            return
        }
        let predicate = store.predicateForReminders(in: nil)
        store.fetchReminders(matching: predicate) { [weak self] reminders in
            let mapped = (reminders ?? [])
                .filter { !$0.isCompleted }
                .map { reminder in
                    ReminderItem(
                        id: reminder.calendarItemIdentifier,
                        title: reminder.title ?? "Reminder",
                        due: reminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) },
                        listColor: reminder.calendar?.color ?? .systemOrange
                    )
                }
                .sorted { lhs, rhs in
                    (lhs.due ?? .distantFuture) < (rhs.due ?? .distantFuture)
                }
            Task { @MainActor in
                self?.items = Array(mapped.prefix(8))
            }
        }
    }

    func complete(_ item: ReminderItem) {
        let predicate = store.predicateForReminders(in: nil)
        store.fetchReminders(matching: predicate) { [weak self] reminders in
            guard let reminder = reminders?.first(where: { $0.calendarItemIdentifier == item.id }) else { return }
            reminder.isCompleted = true
            try? self?.store.save(reminder, commit: true)
            Task { @MainActor in self?.reload() }
        }
    }
}

// MARK: - Weather

struct WeatherSnapshot: Equatable {
    var temperature: Double
    var apparent: Double
    var code: Int
    var humidity: Double
    var wind: Double
    var place: String
    var hourly: [(Date, Double, Int)] = []
    var daily: [(Date, Double, Double, Int)] = []

    static func == (lhs: WeatherSnapshot, rhs: WeatherSnapshot) -> Bool {
        lhs.temperature == rhs.temperature && lhs.code == rhs.code && lhs.place == rhs.place
    }

    var symbol: String { WeatherCodes.symbol(for: code) }
    var summary: String { WeatherCodes.summary(for: code) }
}

enum WeatherCodes {
    static func symbol(for code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1: return "sun.min.fill"
        case 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57: return "cloud.drizzle.fill"
        case 61, 63, 65, 66, 67: return "cloud.rain.fill"
        case 71, 73, 75, 77: return "cloud.snow.fill"
        case 80, 81, 82: return "cloud.heavyrain.fill"
        case 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func summary(for code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 56, 57: return "Freezing drizzle"
        case 61, 63, 65: return "Rain"
        case 66, 67: return "Freezing rain"
        case 71, 73, 75, 77: return "Snow"
        case 80, 81, 82: return "Showers"
        case 85, 86: return "Snow showers"
        case 95, 96, 99: return "Thunderstorm"
        default: return "Cloudy"
        }
    }
}

@MainActor
final class WeatherService: ObservableObject {
    @Published private(set) var snapshot: WeatherSnapshot?
    @Published private(set) var status: String = "Locating…"
    @Published private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published private(set) var usingCurrentLocation = true

    private let manager = CLLocationManager()
    private let delegate = LocationDelegate()
    private var timer: Timer?
    private var lastFetch: Date?
    private var refreshTask: Task<Void, Never>?

    init() {
        manager.delegate = delegate
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        usingCurrentLocation = (UserDefaults.standard.string(forKey: "soffit.weatherCity") ?? "").isEmpty
        authorizationStatus = manager.authorizationStatus

        delegate.onLocation = { [weak self] location in
            Task { @MainActor in
                await self?.fetch(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
            }
        }
        delegate.onFailure = { [weak self] message in
            Task { @MainActor in
                self?.status = message
                await self?.fetchFromCity()
            }
        }
        delegate.onAuthorization = { [weak self] status in
            Task { @MainActor in
                self?.authorizationStatus = status
                if status == .authorized || status == .authorizedAlways {
                    self?.manager.requestLocation()
                } else if status == .denied || status == .restricted {
                    self?.status = "Location is off"
                }
            }
        }

        let timer = Timer(timeInterval: 900, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func refresh() {
        authorizationStatus = manager.authorizationStatus
        let settingsCity = UserDefaults.standard.string(forKey: "soffit.weatherCity") ?? ""
        if !settingsCity.isEmpty {
            usingCurrentLocation = false
            Task { await fetchFromCity() }
            return
        }
        usingCurrentLocation = true
        switch manager.authorizationStatus {
        case .notDetermined:
            status = "Asking for location…"
            manager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways:
            manager.requestLocation()
        default:
            status = "Location is off"
        }
    }

    /// Forget any pinned city and ask macOS for the real current location.
    func useCurrentLocation() {
        UserDefaults.standard.removeObject(forKey: "soffit.weatherCity")
        usingCurrentLocation = true
        snapshot = nil
        status = "Locating…"
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways:
            manager.requestLocation()
        default:
            status = "Location is off"
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    func setCity(_ city: String) {
        if city.isEmpty {
            useCurrentLocation()
            return
        }
        UserDefaults.standard.set(city, forKey: "soffit.weatherCity")
        usingCurrentLocation = false
        refreshTask?.cancel()
        refreshTask = Task { await fetchFromCity() }
    }

    private func reverseGeocode(latitude: Double, longitude: Double) async -> String? {
        let geocoder = CLGeocoder()
        let placemark = try? await geocoder.reverseGeocodeLocation(
            CLLocation(latitude: latitude, longitude: longitude)
        ).first
        return placemark?.locality
            ?? placemark?.subAdministrativeArea
            ?? placemark?.administrativeArea
    }

    private func fetchFromCity() async {
        let settingsCity = UserDefaults.standard.string(forKey: "soffit.weatherCity") ?? ""
        guard !settingsCity.isEmpty else {
            status = "Set a city in Settings"
            return
        }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: settingsCity),
            URLQueryItem(name: "count", value: "1")
        ]
        guard let url = components?.url,
              let (data, _) = try? await URLSession.shared.data(from: url) else { return }
        struct GeoResponse: Decodable {
            struct Result: Decodable {
                var latitude: Double
                var longitude: Double
                var name: String
            }
            var results: [Result]?
        }
        guard let geo = try? JSONDecoder().decode(GeoResponse.self, from: data),
              let first = geo.results?.first else {
            status = "City not found"
            return
        }
        await fetch(latitude: first.latitude, longitude: first.longitude, place: first.name)
    }

    private func fetch(latitude: Double, longitude: Double, place: String? = nil) async {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,relative_humidity_2m,wind_speed_10m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "4"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components?.url else { return }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
            formatter.timeZone = TimeZone(identifier: decoded.timezone ?? "UTC")

            var hourly: [(Date, Double, Int)] = []
            if let times = decoded.hourly?.time, let temps = decoded.hourly?.temperature_2m, let codes = decoded.hourly?.weather_code {
                for (index, time) in times.enumerated() where index < temps.count && index < codes.count {
                    if let date = formatter.date(from: time), date >= Date().addingTimeInterval(-3600) {
                        hourly.append((date, temps[index], codes[index]))
                    }
                    if hourly.count >= 6 { break }
                }
            }

            var daily: [(Date, Double, Double, Int)] = []
            if let times = decoded.daily?.time,
               let highs = decoded.daily?.temperature_2m_max,
               let lows = decoded.daily?.temperature_2m_min,
               let codes = decoded.daily?.weather_code {
                for (index, time) in times.enumerated() where index < highs.count && index < lows.count && index < codes.count {
                    if let date = formatter.date(from: time + "T12:00") {
                        daily.append((date, highs[index], lows[index], codes[index]))
                    }
                }
            }

            let zoneName = decoded.timezone?.components(separatedBy: "/").last?.replacingOccurrences(of: "_", with: " ") ?? "Local"
            let name: String
            if let place {
                name = place
            } else if let resolved = await reverseGeocode(latitude: latitude, longitude: longitude) {
                name = resolved
            } else {
                name = zoneName
            }
            snapshot = WeatherSnapshot(
                temperature: decoded.current?.temperature_2m ?? 0,
                apparent: decoded.current?.apparent_temperature ?? 0,
                code: decoded.current?.weather_code ?? 0,
                humidity: decoded.current?.relative_humidity_2m ?? 0,
                wind: decoded.current?.wind_speed_10m ?? 0,
                place: name,
                hourly: hourly,
                daily: daily
            )
            status = name
            lastFetch = Date()
        } catch {
            status = "Weather unavailable"
        }
    }

    struct OpenMeteoResponse: Decodable {
        struct Current: Decodable {
            var temperature_2m: Double?
            var apparent_temperature: Double?
            var weather_code: Int?
            var relative_humidity_2m: Double?
            var wind_speed_10m: Double?
        }
        struct Hourly: Decodable {
            var time: [String]?
            var temperature_2m: [Double]?
            var weather_code: [Int]?
        }
        struct Daily: Decodable {
            var time: [String]?
            var weather_code: [Int]?
            var temperature_2m_max: [Double]?
            var temperature_2m_min: [Double]?
        }
        var timezone: String?
        var current: Current?
        var hourly: Hourly?
        var daily: Daily?
    }
}

final class LocationDelegate: NSObject, CLLocationManagerDelegate {
    var onLocation: ((CLLocation) -> Void)?
    var onFailure: ((String) -> Void)?
    var onAuthorization: ((CLAuthorizationStatus) -> Void)?

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        onLocation?(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        onFailure?("Location unavailable")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onAuthorization?(manager.authorizationStatus)
        switch manager.authorizationStatus {
        case .authorized, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            onFailure?("Location is off")
        default:
            break
        }
    }
}

// MARK: - Shelf

@MainActor
final class ShelfService: ObservableObject {
    @Published private(set) var items: [ShelfItem] = []

    func add(urls: [URL]) {
        for url in urls where !items.contains(where: { $0.url == url }) {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 44, height: 44)
            items.append(ShelfItem(url: url, name: url.lastPathComponent, isDirectory: isDirectory, icon: icon))
        }
        if items.count > 12 { items.removeFirst(items.count - 12) }
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
    }

    func reveal(_ item: ShelfItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func airDrop(_ item: ShelfItem) {
        guard let service = NSSharingService(named: .sendViaAirDrop) else { return }
        service.perform(withItems: [item.url])
    }

    func clear() {
        items.removeAll()
    }
}
