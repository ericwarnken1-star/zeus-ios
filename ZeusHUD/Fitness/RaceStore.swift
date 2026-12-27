import Foundation
import CoreLocation

/// Strecken früherer GPS-Trainings für das Rennen gegen sich selbst. Liegt nur auf dem iPhone, nicht in der Cloud-Sicherung.
enum RaceStore {
    static let file = "races.json"
    /// Lesen und Schreiben im Hintergrund, damit lange Strecken die Anzeige nicht bremsen
    private static let queue = DispatchQueue(label: "de.zeushud.races", qos: .utility)
    private static func all() -> [RacePast] { Storage.load(file, as: [RacePast].self) ?? [] }

    static func load(_ done: @escaping ([RacePast]) -> Void) {
        queue.async { let l = all(); DispatchQueue.main.async { done(l) } }
    }
    /// Zu kurze Strecken und solche ohne Zeiten werden nicht aufgehoben
    static func add(start: Date, sport: String, route: [RacePoint]) {
        queue.async { if let n = RacePast(start: start, sport: sport, route: route) { Storage.save(RacePast.merge(all(), [n]), file) } }
    }
}

extension RacePoint {
    init(_ l: CLLocation, s: Double? = nil) {
        self.init(lat: l.coordinate.latitude, lon: l.coordinate.longitude, t: Int64((l.timestamp.timeIntervalSince1970 * 1000).rounded()), s: s)
    }
}
