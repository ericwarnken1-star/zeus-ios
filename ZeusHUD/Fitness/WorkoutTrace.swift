import Foundation
import CoreLocation
import HealthKit

/// Puls und Strecke eines Trainings, ausgedünnt für die Seite zum einzelnen Training. Eine kleine Datei je Training, nur auf dem iPhone:
/// nicht in der Cloud-Sicherung, aber beim Umzug aufs neue iPhone dabei.
struct WorkoutTrace: Codable {
    /// Sekunden seit dem Start und BPM
    var hr: [[Double]] = []
    /// Sekunden seit dem Start, Breite, Länge, Sekunden in Bewegung (-1 = nicht bekannt) und Höhe, wenn es eine gab
    var route: [[Double]] = []
    /// Höhenmeter und Sekunden je Pulszone, vor dem Ausdünnen gerechnet
    var climb = 0.0
    var zones: [Double] = []
}

/// Was die Seite zu einem Training zeigt
struct WorkoutInsight {
    var hr: [Sample] = []
    var route: [TrackPoint] = []
    var climb = 0.0
    var zones: [Double] = []
}

extension TrackPoint {
    init(_ l: CLLocation, s: Double? = nil) {
        self.init(lat: l.coordinate.latitude, lon: l.coordinate.longitude, t: Int64((l.timestamp.timeIntervalSince1970 * 1000).rounded()),
                  alt: l.verticalAccuracy > 0 ? l.altitude : nil, s: s)
    }
    var location: CLLocation {
        CLLocation(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), altitude: alt ?? 0, horizontalAccuracy: 5, verticalAccuracy: alt == nil ? -1 : 5,
                   timestamp: Date(timeIntervalSince1970: Double(t) / 1000))
    }
}

enum WorkoutTraces {
    private static let prefix = "spur-", most = 400, beats = 360, points = 600
    private static let queue = DispatchQueue(label: "de.zeushud.traces", qos: .utility)
    private static func file(_ id: String) -> String { "\(prefix)\(id).json" }
    private static func id(_ kind: String, _ start: Date) -> String { "\(kind)-\(Int(start.timeIntervalSince1970))" }
    private static var age: Int { UserDefaults.standard.object(forKey: "zeus.age") as? Int ?? 30 }

    /// Beim Beenden eines Trainings. Schreibt im Hintergrund, damit lange Strecken die Anzeige nicht bremsen.
    static func keep(kind: String, start: Date, hr: [Sample], route: [TrackPoint] = []) {
        guard hr.count > 5 || route.count > 1 else { return }
        let years = age
        queue.async {
            let t0 = start.timeIntervalSince1970
            func cut(_ v: Double, _ f: Double) -> Double { (v * f).rounded() / f }
            var x = WorkoutTrace(climb: cut(WorkoutDetail.climb(route), 10), zones: zones(hr, age: years))
            x.hr = thin(hr, beats).map { [cut($0.t.timeIntervalSince1970 - t0, 10), $0.v.rounded()] }
            x.route = thin(route, points).map { (p: TrackPoint) -> [Double] in
                var l: [Double] = [cut(Double(p.t) / 1000 - t0, 10), cut(p.lat, 1e6), cut(p.lon, 1e6), -1]
                if let s = p.s { l[3] = cut(s, 10) }
                if let a = p.alt { l.append(cut(a, 10)) }
                return l
            }
            Storage.save(x, file(id(kind, start)))
            tidy()
        }
    }

    static func remove(_ w: LoggedWorkout) { queue.async { try? FileManager.default.removeItem(at: Storage.url(file(w.id))) } }

    private static func read(_ w: LoggedWorkout) async -> WorkoutTrace? {
        await withCheckedContinuation { (c: CheckedContinuation<WorkoutTrace?, Never>) in
            queue.async { c.resume(returning: Storage.load(file(w.id), as: WorkoutTrace.self)) }
        }
    }
    private static func points(_ x: WorkoutTrace, _ start: Date) -> [TrackPoint] {
        let t0 = start.timeIntervalSince1970
        return x.route.compactMap { (p: [Double]) -> TrackPoint? in
            guard p.count >= 4 else { return nil }
            return TrackPoint(lat: p[1], lon: p[2], t: Int64(((t0 + p[0]) * 1000).rounded()), alt: p.count > 4 ? p[4] : nil, s: p[3] >= 0 ? p[3] : nil)
        }
    }

    /// Alle früheren Rennen, für `route`
    static func races() async -> [Int64: RacePast] {
        await withCheckedContinuation { (c: CheckedContinuation<[Int64: RacePast], Never>) in
            RaceStore.load { l in c.resume(returning: Dictionary(l.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })) }
        }
    }
    /// Nur die Strecke, für die Rekorde
    static func route(_ w: LoggedWorkout, races: [Int64: RacePast]) async -> [RacePoint] {
        if let x = await read(w), x.route.count > 1 { return points(x, w.start).map(\.race) }
        guard let old = races[Int64((w.start.timeIntervalSince1970 * 1000).rounded())], old.sport == w.kind else { return [] }
        return old.points
    }

    /// Eigene Aufzeichnung, sonst die Strecke aus den früheren Rennen und der Puls aus dem Verlauf der Uhr oder aus Apple Health
    static func load(_ w: LoggedWorkout, watch: [Sample]) async -> WorkoutInsight {
        var out = WorkoutInsight()
        if let x = await read(w) {
            out.hr = x.hr.compactMap { $0.count == 2 ? Sample(t: w.start.addingTimeInterval($0[0]), v: $0[1]) : nil }
            out.route = points(x, w.start)
            out.climb = x.climb; out.zones = x.zones
        }
        if out.route.isEmpty {
            let ms = Int64((w.start.timeIntervalSince1970 * 1000).rounded())
            let old: RacePast? = await withCheckedContinuation { (c: CheckedContinuation<RacePast?, Never>) in
                RaceStore.load { l in c.resume(returning: l.first { $0.id == ms && $0.sport == w.kind }) }
            }
            for p in old?.points ?? [] { out.route.append(TrackPoint(lat: p.lat, lon: p.lon, t: ms + Int64((p.s ?? 0) * 1000), alt: nil, s: p.s)) }
        }
        if out.hr.isEmpty && w.manual != true {
            out.hr = watch.filter { $0.t >= w.start && $0.t <= w.end && $0.v > 0 }
            if out.hr.count < 10 { let h = await health(w.start, w.end); if h.count > out.hr.count { out.hr = h } }
            out.zones = zones(out.hr, age: age)
        }
        // Mit wenigen Messungen wäre die Zeit in den Zonen geraten
        if out.zones.reduce(0, +) < w.seconds * 0.5 { out.zones = [] }
        return out
    }

    private static func health(_ from: Date, _ to: Date) async -> [Sample] {
        guard HKHealthStore.isHealthDataAvailable(), !Screenshots.active else { return [] }
        let unit = HKUnit.count().unitDivided(by: .minute())
        return await withCheckedContinuation { (c: CheckedContinuation<[Sample], Never>) in
            let q = HKSampleQuery(sampleType: HKQuantityType(.heartRate), predicate: HKQuery.predicateForSamples(withStart: from, end: to), limit: 20_000,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, l, _ in
                let list = (l as? [HKQuantitySample]) ?? []
                c.resume(returning: list.map { Sample(t: $0.startDate, v: $0.quantity.doubleValue(for: unit)) })
            }
            HealthExporter.shared.store.execute(q)
        }
    }

    /// Sekunden je Zone 1 bis 5. Eine Messung zählt bis zur nächsten, höchstens 30 Sekunden lang.
    private static func zones(_ hr: [Sample], age: Int) -> [Double] {
        var out = [Double](repeating: 0, count: 5)
        for (a, b) in zip(hr, hr.dropFirst()) {
            let z = PulseMath.zone(Int(a.v), age: age)
            if (1...5).contains(z) { out[z - 1] += min(30, max(0, b.t.timeIntervalSince(a.t))) }
        }
        return out
    }

    /// Höchstens `n` Einträge, gleichmäßig verteilt, der erste und der letzte bleiben
    private static func thin<T>(_ l: [T], _ n: Int) -> [T] { l.count <= n ? l : (0..<n).map { l[$0 * (l.count - 1) / (n - 1)] } }

    /// Die ältesten Dateien löschen, wenn es zu viele werden
    private static func tidy() {
        let dir = Storage.url("x").deletingLastPathComponent()
        let all = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasPrefix(prefix) && $0.hasSuffix(".json") }
        guard all.count > most else { return }
        func time(_ n: String) -> Int { Int(n.dropLast(5).split(separator: "-").last ?? "") ?? 0 }
        for n in all.sorted(by: { time($0) < time($1) }).prefix(all.count - most) { try? FileManager.default.removeItem(at: Storage.url(n)) }
    }
}
