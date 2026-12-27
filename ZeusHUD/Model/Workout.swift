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
    private var startSteps: Int?
    private var startMeters: Double?
    private(set) var kcal: Double = 0
    /// Kalorien-Schätzung über MET, falls kein Puls kommt (Mini-Workouts)
    var fallbackKcal: Double = 0

    var maxHR: Int { 220 - age }
    func zone(_ bpm: Int) -> Int {
        let p = Double(bpm) / Double(maxHR)
        switch p { case ..<0.6: return 1; case ..<0.7: return 2; case ..<0.8: return 3; case ..<0.9: return 4; default: return 5 }
    }
    static let zoneNames = [1: "Locker", 2: "Fettverbrennung", 3: "Ausdauer", 4: "Schwelle", 5: "Maximum"]

    var avgHR: Int? { samples.isEmpty ? nil : Int(samples.map(\.v).reduce(0, +) / Double(samples.count)) }
    var maxSeen: Int? { samples.map(\.v).max().map(Int.init) }

    func begin(steps: Int?, meters: Double?) {
        start = Date(); lastTick = Date(); lastSnap = Date(); elapsed = 0; pausedTotal = 0
        samples = []; zoneSeconds = [:]; kcal = 0; fallbackKcal = 0; result = ""
        startSteps = steps; startMeters = meters
        running = true; paused = false
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tickClock() }
        LiveWorkout.free.start(sport, meters: nil)
    }

    private func showLive(now: Bool = false) {
        LiveWorkout.free.update(elapsed: elapsed, paused: paused, bpm: WatchManager.current?.bpm, meters: nil, speed: nil, kcal: kcal, now: now)
    }

    func togglePause() { paused.toggle(); if paused { snapshot() }; if running { showLive(now: true) } }

    /// Zwischenstand sichern, falls iOS die App während des Trainings beendet
    private func snapshot() {
        guard running, let s = start else { return }
        lastSnap = Date()
        var dist: Double?
        if let a = startMeters, let b = WatchManager.current?.meters, b > a { dist = b - a }
        let id = sport.id, e = elapsed, h = samples, now = lastSnap, m = dist
        let k = kcal < 1 ? sport.met * Double(weight) * elapsed / 3600 : kcal
        WorkoutRescue.save(WorkoutRescue.free) { ActiveWorkout(sport: id, start: s, savedAt: now, elapsed: e, kcal: k, meters: m, hr: h) }
    }

    private func tickClock() {
        let now = Date(), dt = now.timeIntervalSince(lastTick)
        lastTick = now
        if paused { pausedTotal += dt; return }
        elapsed += dt
        if now.timeIntervalSince(lastSnap) >= WorkoutRescue.interval { snapshot() }
        showLive()
    }

    /// Vom WatchManager bei jedem Live-Puls aufgerufen
    func add(bpm: Int) {
        guard running, !paused, bpm > 0 else { return }
        let now = Date()
        let dt = samples.last.map { min(10, now.timeIntervalSince($0.t)) } ?? 0
        samples.append(Sample(t: now, v: Double(bpm)))
        zoneSeconds[zone(bpm), default: 0] += dt
        // Keytel-Formel (vereinfacht, Mittelwert Mann/Frau), kcal pro Minute
        let perMin = max(0, (-55.0969 + 0.6309 * Double(bpm) + 0.1988 * Double(weight) + 0.2017 * Double(age)) / 4.184)
        kcal += perMin * dt / 60
    }

    /// Abbrechen, ohne das Training zu speichern
    func discard() {
        timer?.invalidate(); timer = nil
        running = false; start = nil
        LiveWorkout.free.end(saved: false)
        WorkoutRescue.clear(WorkoutRescue.free)
    }

    func finish(steps: Int?, meters: Double?, notify: Bool) {
        timer?.invalidate(); timer = nil
        running = false
        guard let s = start else { return }
        let end = Date()
        let dist: Double? = {
            guard let a = startMeters, let b = meters, b > a else { return nil }
            return b - a
        }()
        let hrSamples = samples
        if kcal < 1 { kcal = fallbackKcal > 0 ? fallbackKcal : sport.met * Double(weight) * elapsed / 3600 }
        let energy = kcal, sp = self.sport
        LiveWorkout.free.end(saved: true, elapsed: elapsed, avg: avgHR, kcal: energy)
        result = "Speichere Training…"
        Task { @MainActor in
            // Zuerst in der App speichern, Apple Health danach getrennt
            WorkoutLog.add(kind: sp.id, start: s, end: end, kcal: energy, meters: dist, avgHR: self.avgHR.map(Double.init), maxHR: self.maxSeen.map(Double.init))
            WorkoutRescue.clear(WorkoutRescue.free)
            Badges.shared.record(.workout)
            Cloud.shared.uploadWorkout(kind: sp.id, start: s, end: end, kcal: energy, avgHR: self.avgHR, maxHR: self.maxSeen, meters: dist)
            Cloud.shared.postToFeed(sport: sp.id, title: sp.name, start: s, seconds: Int(end.timeIntervalSince(s)), meters: dist, kcal: energy, avgHR: self.avgHR.map(Double.init))
            XP.shared.workout(minutes: end.timeIntervalSince(s) / 60, meters: dist ?? 0)
            let mins = Int(self.elapsed / 60)
            self.result = "Gespeichert: \(mins) min, \(Int(energy)) kcal" + (self.avgHR.map { ", Ø \($0) BPM" } ?? "")
            if notify { Notifier.shared.post("Training gespeichert", self.result, id: "workout") }
            do {
                try await HealthExporter.shared.saveWorkout(kind: sp.hk, start: s, end: end, kcal: energy, meters: dist, hr: hrSamples, distanceType: sp.distanceType)
                self.result += ". Auch in Apple Health."
            } catch {
                self.result += ". Apple Health hat es nicht angenommen (\(error.localizedDescription)), in DigiFit ist es gespeichert."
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
}

enum WorkoutLog {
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

    static func add(kind: String, start: Date, end: Date, kcal: Double, meters: Double?, avgHR: Double?, maxHR: Double?) {
        var list = all()
        let w = LoggedWorkout(kind: kind, start: start, end: end, kcal: kcal, meters: meters, avgHR: avgHR, maxHR: maxHR)
        guard !list.contains(where: { $0.id == w.id }) else { return }
        list.append(w)
        Storage.save(list, "workouts.json")
    }
}
