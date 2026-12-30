import Foundation
import CoreLocation

/// Zwischenstand eines laufenden Trainings. Liegt nur auf dem iPhone, nicht in der Cloud-Sicherung.
struct ActiveWorkout: Codable {
    struct Point: Codable {
        var lat, lon, alt, hAcc, vAcc, course, speed: Double
        var t: Date
        /// Sekunden in Bewegung seit dem Start (fehlt bei älteren Zwischenständen)
        var s: Double?
        init(_ l: CLLocation, s: Double? = nil) {
            self.s = s
            lat = l.coordinate.latitude; lon = l.coordinate.longitude; alt = l.altitude
            hAcc = l.horizontalAccuracy; vAcc = l.verticalAccuracy; course = l.course; speed = l.speed; t = l.timestamp
        }
        var location: CLLocation {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), altitude: alt,
                       horizontalAccuracy: hAcc, verticalAccuracy: vAcc, course: course, speed: speed, timestamp: t)
        }
    }
    var sport: String
    var start: Date
    var savedAt = Date()
    var elapsed: TimeInterval
    var kcal: Double
    var meters: Double?
    var hr: [Sample]
    var route: [Point] = []
    var splits: [TimeInterval] = []
    var live = false
    /// Pausen in Sekunden (fehlt bei älteren Zwischenständen)
    var paused: TimeInterval?
}

/// Sichert laufende Trainings alle 30 Sekunden. Beendet iOS die App mittendrin,
/// wird das Training beim nächsten Öffnen bis zum letzten Zwischenstand gespeichert.
enum WorkoutRescue {
    static let gps = "run-active.json", free = "workout-active.json"
    static let interval: TimeInterval = 30
    private static let queue = DispatchQueue(label: "de.zeushud.rescue", qos: .utility)

    /// `make` läuft im Hintergrund, damit lange Strecken die Anzeige nicht bremsen
    static func save(_ name: String, _ make: @escaping () -> ActiveWorkout) {
        queue.async { Storage.save(make(), name) }
    }
    /// Kommt durch die Warteschlange immer nach dem letzten Zwischenstand
    static func clear(_ name: String) {
        queue.async { try? FileManager.default.removeItem(at: Storage.url(name)) }
    }

    /// Beim Start der App: abgebrochene Trainings in DigiFit speichern
    @MainActor static func recover() -> [ActiveWorkout] {
        guard !Screenshots.active else { return [] }
        var out: [ActiveWorkout] = []
        if !RunSession.shared.running, let a = take(gps) { out.append(a) }
        if WatchManager.current?.workout.running != true, let a = take(free) { out.append(a) }
        return out
    }

    @MainActor private static func take(_ name: String) -> ActiveWorkout? {
        guard let a = Storage.load(name, as: ActiveWorkout.self) else { return nil }
        defer { clear(name) }
        // Zu kurz, oder beim Beenden schon gespeichert und nur die Datei blieb liegen
        guard a.elapsed > 30, !WorkoutLog.all().contains(where: { $0.kind == a.sport && Int($0.start.timeIntervalSince1970) == Int(a.start.timeIntervalSince1970) }) else { return nil }
        let hrs = a.hr.map(\.v), sp = Sports.by(a.sport)
        WorkoutLog.add(kind: a.sport, start: a.start, end: a.savedAt, kcal: a.kcal, meters: a.meters, avgHR: average(hrs), maxHR: hrs.max(), paused: a.paused ?? 0)
        WorkoutTraces.keep(kind: a.sport, start: a.start, hr: a.hr, route: a.route.map { TrackPoint($0.location, s: $0.s) })
        Rec.shared.saved(kind: a.sport, start: a.start, route: a.route.map { RacePoint($0.location, s: $0.s) })
        Badges.shared.record(.workout)
        XP.shared.workout(minutes: a.elapsed / 60, meters: a.meters ?? 0)
        if name == gps {
            WeekStories.keep(a.route.map { ($0.lat, $0.lon) }, of: a.start)
            Records.shared.noteRun(meters: a.meters ?? 0, seconds: a.elapsed, splits: a.splits)
            RaceStore.add(start: a.start, sport: a.sport, route: a.route.map { RacePoint($0.location, s: $0.s) })
        }
        let dist = a.meters.map { String(format: "%.2f km, ", locale: german, $0 / 1000) } ?? ""
        let text = "\(sp.name): \(dist)\(Int(a.elapsed / 60)) min. DigiFit wurde währenddessen beendet, gespeichert ist der letzte Zwischenstand."
        Notifier.shared.post("Training gerettet", text, id: "rescue")
        Router.shared.flash("Training gerettet: \(sp.name), \(dist)\(Int(a.elapsed / 60)) min")
        return a
    }

    /// Danach, wenn Pro und Einwilligung bekannt sind: Apple Health und Cloud wie bei einem normalen Training
    @MainActor static func publish(_ list: [ActiveWorkout]) async {
        for a in list {
            let hrs = a.hr.map(\.v), avg = average(hrs), sp = Sports.by(a.sport)
            if a.live { Cloud.shared.stopLive() }
            Cloud.shared.uploadWorkout(kind: a.sport, start: a.start, end: a.savedAt, kcal: a.kcal,
                                       avgHR: avg.map { Int($0) }, maxHR: hrs.max().map { Int($0) }, meters: a.meters, seconds: a.elapsed)
            Strava.shared.saved(kind: a.sport, start: a.start, seconds: a.elapsed, meters: a.meters, kcal: a.kcal, hr: a.hr, route: a.route.map { TrackPoint($0.location, s: $0.s) })
            Cloud.shared.postToFeed(sport: a.sport, title: sp.name, start: a.start, seconds: Int(a.elapsed), meters: a.meters, kcal: a.kcal, avgHR: avg)
            try? await HealthExporter.shared.saveWorkout(kind: sp.hk, start: a.start, end: a.savedAt, kcal: a.kcal, meters: a.meters,
                                                         hr: a.hr, route: a.route.map(\.location), distanceType: sp.distanceType)
        }
    }

    private static func average(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
}
