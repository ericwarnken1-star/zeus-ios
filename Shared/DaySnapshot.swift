import Foundation

/// Tageswerte, die die App für die Widgets ablegt (App-Gruppe). App und Widget benutzen dieselbe Datei.
struct DaySnapshot: Codable {
    var bpm: Int?
    var steps: Int?
    var stepGoal: Int = 10_000
    var readiness: Int?
    var sleepH: Double?
    var kcal: Double?
    var kcalGoal: Double?
    var water: Double?
    var updated: Date = .distantPast

    private static let key = "widget.snapshot"
    private static var store: UserDefaults? { UserDefaults(suiteName: "group.de.zeushud.app") }

    static func load() -> DaySnapshot {
        guard let d = store?.data(forKey: key), let s = try? JSONDecoder().decode(DaySnapshot.self, from: d) else { return DaySnapshot() }
        return s
    }

    func save() {
        if let d = try? JSONEncoder().encode(self) { Self.store?.set(d, forKey: Self.key) }
    }

    /// Was davon zu dieser Uhrzeit noch stimmt: der Puls gilt eine Stunde, alles andere bis Mitternacht
    func valid(at now: Date) -> DaySnapshot {
        var s = self
        if now.timeIntervalSince(updated) > 3600 { s.bpm = nil }
        if !Calendar.current.isDate(updated, inSameDayAs: now) {
            s.steps = nil; s.readiness = nil; s.sleepH = nil
            s.kcal = 0; s.water = 0
        }
        return s
    }
}
