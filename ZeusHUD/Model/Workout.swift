import Foundation
import HealthKit

/// Trainings-Modus: misst Dauer, Puls und Zonen mit dem Live-Puls der Uhr und speichert
/// das Training als Workout in Apple Health.
final class WorkoutSession: ObservableObject {
    enum Kind: String, CaseIterable, Identifiable {
        case run, walk, cycle, strength, hiit, other
        var id: String { rawValue }
        var label: String {
            switch self { case .run: return "Joggen"; case .walk: return "Gehen"; case .cycle: return "Rad"
            case .strength: return "Gym"; case .hiit: return "HIIT"; case .other: return "Sonstiges" }
        }
        var hk: HKWorkoutActivityType {
            switch self { case .run: return .running; case .walk: return .walking; case .cycle: return .cycling
            case .strength: return .traditionalStrengthTraining; case .hiit: return .highIntensityIntervalTraining; case .other: return .other }
        }
    }

    @Published var kind: Kind = .run { didSet { sport = Sports.from(kind: kind) } }
    /// Gewählte Sportart (alle Apple-Health-Sportarten)
    @Published var sport: Sport = Sports.by("run")
    @Published private(set) var running = false
    @Published private(set) var paused = false
    @Published private(set) var start: Date?
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var samples: [Sample] = []
    @Published private(set) var zoneSeconds: [Int: TimeInterval] = [:]
    @Published var result = ""
    /// Kennung des eben gespeicherten Trainings, für „Training ansehen“
    @Published private(set) var saved: String?

    /// Alter für die Pulszonen (max. Puls = 220 − Alter)
    @Published var age: Int = UserDefaults.standard.object(forKey: "zeus.age") as? Int ?? 30 {
        didSet { UserDefaults.standard.set(age, forKey: "zeus.age") }
    }
    /// Gewicht für die Kalorien-Schätzung
    @Published var weight: Int = UserDefaults.standard.object(forKey: "zeus.weight") as? Int ?? 75 {
        didSet { UserDefaults.standard.set(weight, forKey: "zeus.weight") }
    }

    private var timer: Timer?
    private var lastTick = Date()
    private var lastSnap = Date()
    private var pausedTotal: TimeInterval = 0
    private var pauseStart: Date?
    private var pauses: [DateInterval] = []
    private var male: Bool?
    private var startSteps: Int?
    private var startMeters: Double?
    private(set) var kcal: Double = 0
    /// Kalorien-Schätzung über MET, falls kein Puls kommt (Kurz-Trainings)
    var fallbackKcal: Double = 0

    var maxHR: Int { 220 - age }
    /// 0 = noch unter Zone 1
    func zone(_ bpm: Int) -> Int { PulseMath.zone(bpm, age: age) }
    static let zoneNames = [1: "Locker", 2: "Fettverbrennung", 3: "Ausdauer", 4: "Schwelle", 5: "Maximum"]

    var avgHR: Int? { samples.isEmpty ? nil : Int(samples.map(\.v).reduce(0, +) / Double(samples.count)) }
    var maxSeen: Int? { samples.map(\.v).max().map(Int.init) }

    func begin(steps: Int?, meters: Double?) {
        start = Date(); lastTick = Date(); lastSnap = Date(); elapsed = 0; pausedTotal = 0
        pauses = []; pauseStart = nil
        male = Storage.load("body.json", as: BodyInfo.self)?.male
        samples = []; zoneSeconds = [:]; kcal = 0; fallbackKcal = 0; result = ""; saved = nil
        startSteps = steps; startMeters = meters
        running = true; paused = false
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tickClock() }
        LiveWorkout.free.start(sport, meters: nil)
    }

    private func showLive(now: Bool = false) {
        LiveWorkout.free.update(elapsed: elapsed, paused: paused, bpm: WatchManager.current?.bpm, meters: nil, speed: nil, kcal: kcal, now: now)
    }

    func togglePause() {
        guard running else { return }
        tickClock()   // bis hierher abrechnen
        paused.toggle()
        if paused { pauseStart = Date(); snapshot() } else { endPause() }
        showLive(now: true)
    }

    private func endPause() {
        guard let p = pauseStart else { return }
        pauses.append(DateInterval(start: p, end: max(p, Date()))); pauseStart = nil
    }

    /// Zwischenstand sichern, falls iOS die App während des Trainings beendet
    private func snapshot() {
        guard running, let s = start else { return }
        lastSnap = Date()
        var dist: Double?
        if let a = startMeters, let b = WatchManager.current?.meters, b > a { dist = b - a }
        let id = sport.id, e = elapsed, h = samples, now = lastSnap, m = dist
        let k = kcal, p = pausedTotal
        WorkoutRescue.save(WorkoutRescue.free) { ActiveWorkout(sport: id, start: s, savedAt: now, elapsed: e, kcal: k, meters: m, hr: h, paused: p) }
    }

    private func tickClock() {
        let now = Date(), dt = now.timeIntervalSince(lastTick)
        lastTick = now
        if paused { pausedTotal += dt; return }
        elapsed += dt
        // Mit Puls: Zonen und Kalorien aus dem Puls. Ohne Puls oder nach einer Lücke: Schätzung über den MET-Wert der Sportart.
        if let b = WatchManager.current?.bpm, b > 0, dt < 15 {
            let z = zone(b)
            if z > 0 { zoneSeconds[z, default: 0] += dt }
            kcal += PulseMath.kcalPerMin(bpm: b, kg: Double(weight), age: age, male: male) * dt / 60
        } else {
            kcal += sport.met * Double(weight) * dt / 3600
        }
        if now.timeIntervalSince(lastSnap) >= WorkoutRescue.interval { snapshot() }
        showLive()
    }

    /// Vom WatchManager bei jedem Live-Puls aufgerufen
    func add(bpm: Int) {
        guard running, !paused, bpm > 0 else { return }
        samples.append(Sample(t: Date(), v: Double(bpm)))
    }

    /// Abbrechen, ohne das Training zu speichern
    func discard() {
        timer?.invalidate(); timer = nil
        running = false; paused = false; start = nil; result = ""; saved = nil
        LiveWorkout.free.end(saved: false)
        WorkoutRescue.clear(WorkoutRescue.free)
    }

    func finish(steps: Int?, meters: Double?, notify: Bool) {
        guard running, let s = start else { return }
        tickClock()
        endPause()
        guard elapsed >= 60 else { discard(); result = "Training verworfen (kürzer als 1 Minute)."; return }
        timer?.invalidate(); timer = nil
        running = false; paused = false
        let end = Date()
        let dist: Double? = {
            guard let a = startMeters, let b = meters, b > a else { return nil }
            return b - a
        }()
        let hrSamples = samples
        if fallbackKcal > 0 && kcal < fallbackKcal / 2 { kcal = fallbackKcal }
        let energy = kcal, sp = self.sport, secs = elapsed, breaks = pauses, off = pausedTotal
        LiveWorkout.free.end(saved: true, elapsed: elapsed, avg: avgHR, kcal: energy)
        result = "Speichere Training …"
        Task { @MainActor in
            // Zuerst in der App speichern, Apple Health danach getrennt
            WorkoutLog.add(kind: sp.id, start: s, end: end, kcal: energy, meters: dist, avgHR: self.avgHR.map(Double.init), maxHR: self.maxSeen.map(Double.init), paused: off)
            WorkoutTraces.keep(kind: sp.id, start: s, hr: hrSamples)
            Rec.shared.saved(kind: sp.id, start: s)
            self.saved = "\(sp.id)-\(Int(s.timeIntervalSince1970))"
            WorkoutRescue.clear(WorkoutRescue.free)
            Badges.shared.record(.workout)
            Cloud.shared.uploadWorkout(kind: sp.id, start: s, end: end, kcal: energy, avgHR: self.avgHR, maxHR: self.maxSeen, meters: dist, seconds: secs)
            Strava.shared.saved(kind: sp.id, start: s, seconds: secs, meters: dist, kcal: energy, hr: hrSamples)
            Cloud.shared.postToFeed(sport: sp.id, title: sp.name, start: s, seconds: Int(secs), meters: dist, kcal: energy, avgHR: self.avgHR.map(Double.init))
            XP.shared.workout(minutes: secs / 60, meters: dist ?? 0)
            let mins = Int(secs / 60)
            self.result = "Gespeichert: \(mins) min, \(Int(energy).formatted()) kcal" + (self.avgHR.map { ", Ø \($0) BPM" } ?? "")
            if notify { Notifier.shared.post("Training gespeichert", self.result, id: "workout") }
            do {
                try await HealthExporter.shared.saveWorkout(kind: sp.hk, start: s, end: end, kcal: energy, meters: dist, hr: hrSamples, distanceType: sp.distanceType, pauses: breaks)
                self.result += ". Auch in Apple Health."
            } catch {
                self.result += ". Apple Health hat es nicht angenommen (\(HealthExporter.text(error))), in DigiFit ist es gespeichert."
            }
        }
    }
}


/// Alle beendeten Trainings in der App (unabhängig von Apple Health)
struct LoggedWorkout: Codable, Identifiable {
    var id: String { "\(kind)-\(Int(start.timeIntervalSince1970))" }
    let kind: String
    let start: Date
    let end: Date
    let kcal: Double
    let meters: Double?
    let avgHR: Double?
    let maxHR: Double?
    /// Pausen in Sekunden (ältere Einträge: nicht aufgezeichnet)
    var paused: Double?
    /// Von Hand nachgetragen
    var manual: Bool?
    /// Trainingszeit ohne Pausen
    var seconds: Double { max(0, end.timeIntervalSince(start) - (paused ?? 0)) }
}

enum WorkoutLog {
    /// Ein Training ist dazugekommen oder gelöscht
    static let changed = Notification.Name("workouts.changed")
    private static func save(_ l: [LoggedWorkout]) { Storage.save(l, "workouts.json"); NotificationCenter.default.post(name: changed, object: nil) }

    static func all() -> [LoggedWorkout] { Storage.load("workouts.json", as: [LoggedWorkout].self) ?? [] }
    /// Trainings von heute. Wird bei jedem Pulswert gebraucht, deshalb nur neu gelesen, wenn sich die Datei oder der Tag geändert hat.
    static func today() -> [LoggedWorkout] {
        let changed = Storage.modified("workouts.json"), day = Calendar.current.startOfDay(for: Date())
        if let c = cache, c.changed == changed, c.day == day { return c.list }
        let list = all().filter { $0.start >= day }
        cache = (changed, day, list)
        return list
    }
    private static var cache: (changed: Date?, day: Date, list: [LoggedWorkout])?

    static func add(kind: String, start: Date, end: Date, kcal: Double, meters: Double?, avgHR: Double?, maxHR: Double?, paused: Double = 0, manual: Bool = false) {
        var list = all()
        let w = LoggedWorkout(kind: kind, start: start, end: end, kcal: kcal, meters: meters, avgHR: avgHR, maxHR: maxHR, paused: paused > 0 ? paused : nil, manual: manual ? true : nil)
        guard !list.contains(where: { $0.id == w.id }) else { return }
        list.append(w)
        // Nachgetragenes liegt zwischen den anderen
        if manual { list.sort { $0.start < $1.start } }
        save(list)
    }

    static func remove(_ w: LoggedWorkout) {
        save(all().filter { $0.id != w.id }); WorkoutTraces.remove(w); AutoImport.forget(w.start)
        Task { @MainActor in Strava.shared.forget(w) }
    }

    /// Mehrere auf einmal (Import, höchstens die letzten 2000). Beginnt schon eines keine Minute davor oder danach, ist es dasselbe Training.
    /// Gibt zurück, was wirklich neu war.
    @discardableResult static func addMany(_ new: [LoggedWorkout]) -> [LoggedWorkout] {
        let list = all()
        var starts = Dictionary(grouping: list.map(\.start)) { Int($0.timeIntervalSince1970 / 60) }
        let fresh = new.sorted { $0.start < $1.start }.suffix(2000).filter { w in
            let m = Int(w.start.timeIntervalSince1970 / 60)
            guard !(m - 1...m + 1).contains(where: { starts[$0]?.contains { abs($0.timeIntervalSince(w.start)) < 60 } ?? false }) else { return false }
            starts[m, default: []].append(w.start)
            return true
        }
        if !fresh.isEmpty { save((list + fresh).sorted { $0.start < $1.start }) }
        return Array(fresh)
    }
}
